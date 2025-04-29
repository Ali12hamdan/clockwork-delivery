#!/usr/bin/env bash
# Vault dev mode is confined to a fresh kind cluster and generated values.
set -euo pipefail
umask 077
tmp=$(mktemp -d)
export KUBECONFIG="$tmp/config"
cluster="vault-$(basename "$tmp" | tr '[:upper:]' '[:lower:]' | tr -dc 'a-z0-9')"
cleanup() {
  kind delete cluster --name "$cluster" || true
  rm -r -- "$tmp"
}
trap cleanup EXIT
curl -fsSL --retry 3 https://helm.releases.hashicorp.com/vault-0.35.0.tgz -o "$tmp/chart.tgz"
echo "af113ee85a97e425dabd2c6a92f04cd46716a370c0dc4e66034d456647ada1de  $tmp/chart.tgz" | sha256sum --check
server=hashicorp/vault@sha256:dfa48c2fa2b0099ccb47681ec5c4804bf5aec9d6879ecfee07ad4b92a5427ad6
injector=hashicorp/vault-k8s@sha256:9a8b5abfc04052a754c37c138bfda9ae6d8de0117c07e902be1ac083fc58f9b6
docker pull "$server"
docker pull "$injector"
docker tag "$server" clockwork-vault:2.2.2
docker tag "$injector" clockwork-injector:1.8.0
kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s
docker save clockwork-go:local clockwork-python:local clockwork-vault:2.2.2 clockwork-injector:1.8.0 |
  docker exec -i "$cluster-control-plane" ctr -n k8s.io images import --platform linux/amd64 -
openssl rand -hex 32 | tr -d '\n' > "$tmp/token"
helm install vault "$tmp/chart.tgz" --wait --timeout 150s \
  --set server.dev.enabled=true --set-file server.dev.devRootToken="$tmp/token" \
  --set injector.image.repository=clockwork-injector \
  --set server.image.repository=clockwork-vault,injector.agentImage.repository=clockwork-vault

# Only synthetic data enters this disposable cluster. Never echo the values.
age-keygen -o "$tmp/age.key" 2>/dev/null
export SOPS_AGE_KEY_FILE="$tmp/age.key"
openssl rand -hex 32 | tr -d '\n' > "$tmp/value"
kubectl create secret generic demo --from-file=marker="$tmp/value" --dry-run=client -o yaml |
  sops encrypt --age "$(age-keygen -y "$tmp/age.key")" --encrypted-regex '^data$' \
    --input-type yaml --output-type yaml /dev/stdin > "$tmp/demo.enc.yaml"
grep -q 'ENC\[AES256_GCM' "$tmp/demo.enc.yaml"
sops decrypt "$tmp/demo.enc.yaml" | kubectl create -f -
kubectl get secret demo -o jsonpath='{.data.marker}' | base64 --decode | cmp - "$tmp/value"
kubectl delete secret demo
echo "SOPS round trip matched the generated marker"

vault() {
  # Expand the dev token and positional parameters only inside the Vault pod.
  # shellcheck disable=SC2016
  kubectl exec -i vault-0 -- sh -ec 'export VAULT_TOKEN=$VAULT_DEV_ROOT_TOKEN_ID; exec vault "$@"' sh "$@"
}
vault auth enable kubernetes
vault write auth/kubernetes/config kubernetes_host=https://kubernetes.default.svc:443
vault policy write reader - <<'HCL'
path "secret/data/clock" {
  capabilities = ["read"]
}
HCL
vault write auth/kubernetes/role/clock bound_service_account_names=sealed-python \
  bound_service_account_namespaces=default audience=https://kubernetes.default.svc.cluster.local policies=reader ttl=5m
vault kv put secret/clock marker=- < "$tmp/value" >/dev/null
helm install sealed deploy/chart --wait --timeout 150s \
  --set vault.enabled=true,vault.role=clock,vault.path=secret/data/clock
kubectl exec -i sealed-python-0 -c python -- python -c '
import pathlib, sys
expected = sys.stdin.buffer.read()
actual = pathlib.Path("/vault/secrets/demo").read_bytes()
if not expected or expected not in actual:
    raise SystemExit("Injected marker mismatch")
print("Vault agent delivered the expected value to the Python container")
' < "$tmp/value"
