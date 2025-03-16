#!/usr/bin/env bash
# Run only in a dedicated Linux kind cluster. No user kubeconfig is loaded.
set -euo pipefail
tmp=$(mktemp -d)
export KUBECONFIG="$tmp/config"
cluster="argo-$(basename "$tmp" | tr '[:upper:]' '[:lower:]' | tr -dc 'a-z0-9')"
cleanup() {
  if [[ -f "$tmp/git.pid" ]]; then kill "$(cat "$tmp/git.pid")" || true; fi
  kind delete cluster --name "$cluster"
  rm -r -- "$tmp"
}
trap cleanup EXIT
kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s

# Stage only the architecture in use, including on Docker's containerd image store.
argo_image=quay.io/argoproj/argocd:v3.6.7
redis_image=public.ecr.aws/docker/library/redis:8.10.1-alpine
docker pull "$argo_image"
# Both registries carry the same official image. Keep the upstream manifest's
# name inside kind, even when one registry rate-limits the hosted runner.
digest=sha256:ef216d85ec44f4fdf7c0e6df2d1757a4734ed32fbb278cabd3181b5a27353b79
source="docker.io/library/redis@$digest"
if ! docker pull "$source"; then
  source="public.ecr.aws/docker/library/redis@$digest"
  docker pull "$source"
fi
docker tag "$source" "$redis_image"
docker save "$argo_image" "$redis_image" clockwork-go:local clockwork-python:local |
  docker exec -i "$cluster-control-plane" ctr -n k8s.io images import --platform linux/amd64 -

curl -fsSL --retry 3 https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/core-install.yaml \
  -o "$tmp/core.yaml"
echo "4ef58c3726ada9932de025ac6891cf473e2aefacfbf4d70b63a44f287947094f  $tmp/core.yaml" | sha256sum --check
kubectl create namespace argocd
kubectl create namespace rehearsal
kubectl config set-context --current --namespace=argocd
sed 's/imagePullPolicy: Always/imagePullPolicy: IfNotPresent/g' "$tmp/core.yaml" |
  kubectl apply --server-side -n argocd -f -
kubectl rollout status deployment/argocd-repo-server --timeout=150s
kubectl rollout status statefulset/argocd-application-controller --timeout=150s

revision=$(git rev-parse HEAD)
# A push to main reads the public origin. Local and PR runs serve a temporary
# read-only mirror on the kind network so they can exercise unpublished changes.
if [[ "${GITHUB_EVENT_NAME:-}" == push && "${GITHUB_REF:-}" == refs/heads/main ]]; then
  repo="https://github.com/${GITHUB_REPOSITORY}.git"
else
  host=$(docker network inspect kind --format '{{range .IPAM.Config}}{{println .Gateway}}{{end}}' | grep '^[0-9]*\.')
  mkdir "$tmp/git"
  git clone --quiet --bare --single-branch . "$tmp/git/clock.git"
  git daemon --base-path="$tmp/git" --listen="$host" --port=19418 \
    --export-all --pid-file="$tmp/git.pid" --detach "$tmp/git"
  repo="git://$host:19418/clock.git"
fi
kubectl apply -f - <<YAML
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: validation
  namespace: argocd
spec:
  sourceRepos: ["$repo"]
  destinations:
    - namespace: rehearsal
      server: https://kubernetes.default.svc
---
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: trial
  namespace: argocd
spec:
  project: validation
  destination:
    server: https://kubernetes.default.svc
    namespace: rehearsal
  source:
    path: deploy/chart
    repoURL: "$repo"
    targetRevision: "$revision"
YAML

argo() {
  argocd app "$@" --core --config "$tmp/argo-config"
}
wait_for_go() {
  kubectl -n rehearsal wait --for="jsonpath={.status.readyReplicas}=$1" deployment/trial-go --timeout=90s
  kubectl -n rehearsal rollout status deployment/trial-go --timeout=90s
  echo "Ready Go replicas: $1"
}
visit() {
  kubectl -n rehearsal exec trial-python-0 -c python -- python -c \
    "from urllib.request import urlopen;print(urlopen('http://127.0.0.1:5000/$1',timeout=5).read().decode())"
}
argo sync trial --timeout 120
argo wait trial --health --sync --timeout 120
wait_for_go 1
history=$(kubectl -n argocd get application trial -o jsonpath='{.status.history[-1].id}')
visit '' >/dev/null
before=$(visit visits)
kubectl -n argocd patch application trial --type=merge \
  -p '{"spec":{"source":{"helm":{"parameters":[{"name":"go.replicas","value":"2"}]}}}}'
argo sync trial --timeout 120
wait_for_go 2
argo rollback trial "$history" --timeout 120
wait_for_go 1
# Match desired state to the rollback so a later sync keeps the restored version.
kubectl -n argocd patch application trial --type=merge -p '{"spec":{"source":{"helm":null}}}'
argo wait trial --health --sync --timeout 120
after=$(visit visits)
test "$before" = "$after"
visit api/compare
echo "Argo CD rollback succeeded. Visits before $before and after $after"

# Enable self-healing only after the manual history rollback. An automated
# application cannot be rolled back directly with the Argo CD CLI.
kubectl -n argocd patch application trial --type=merge \
  -p '{"spec":{"syncPolicy":{"automated":{"selfHeal":true,"prune":false}}}}'
kubectl -n rehearsal scale deployment/trial-go --current-replicas=1 --replicas=3
echo "Introduced drift: Go requested replicas changed from 1 to 3"
kubectl -n rehearsal wait --for='jsonpath={.spec.replicas}=1' deployment/trial-go --timeout=150s
argo wait trial --health --sync --timeout 120
wait_for_go 1
test "$(visit visits)" = "$before"
echo "Argo CD restored the declared replica count without a manual sync"
