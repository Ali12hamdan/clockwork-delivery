#!/usr/bin/env bash
# Exercise the packaged images without reading or changing the user's kubeconfig.
set -euo pipefail
tmp=$(mktemp -d)
export KUBECONFIG="$tmp/config"
cluster="clock-$(basename "$tmp" | tr '[:upper:]' '[:lower:]' | tr -dc 'a-z0-9')"

cleanup() {
  kind delete cluster --name "$cluster"
  rm -f "$KUBECONFIG"
  rmdir "$tmp"
}
trap cleanup EXIT

kind create cluster --name "$cluster" --kubeconfig "$KUBECONFIG" --wait 120s
docker pull busybox:1.37.0@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028
docker tag busybox@sha256:5b0da975d434fb4475a57a353c505122dffbe8b066b7414a3a4391e20bc41028 clockwork-wget:local
docker save clockwork-go:local clockwork-python:local clockwork-wget:local |
  docker exec -i "$cluster-control-plane" ctr -n k8s.io images import --platform linux/amd64 -
helm install clock deploy/chart --wait --timeout 120s
helm test clock --logs --timeout 60s

# Use the in-pod client so the persistence test needs no host ports.
request() {
  kubectl exec clock-python-0 -c python -- python -c \
    "from urllib.request import urlopen; print(urlopen('http://127.0.0.1:5000/$1', timeout=5).read().decode())"
}
request '' >/dev/null
before=$(request visits)
kubectl delete pod clock-python-0 --wait
kubectl rollout status statefulset/clock-python --timeout=90s
kubectl wait --for=condition=Ready pod/clock-python-0 --timeout=60s
after=$(request visits)
test "$before" = "$after"
echo "Visits survived pod replacement: $after"

# The companion chart intentionally gives each replica an independent claim.
helm install counters experiments/replicas --wait --timeout 120s
kubectl wait --for=condition=Ready pod -l experiment=counters --timeout=90s
echo "Pre-install and post-install HTTP hooks passed"

# Read through the per-pod DNS records from a different workload.
check_counts() {
  kubectl exec -i clock-python-0 -c python -- python - "$1" <<'PY'
import json
import sys
import time
from urllib.request import urlopen

counts = []
for i in range(3):
    base = f"http://counters-{i}.counters:5000/"
    for attempt in range(20):
        try:
            with urlopen(base + "healthz", timeout=3) as response:
                assert response.status == 200
            break
        except OSError:
            if attempt == 19:
                raise
            time.sleep(1)
    if sys.argv[1] == "write":
        for _ in range(i + 1):
            with urlopen(base, timeout=5) as response:
                assert response.status == 200
    with urlopen(base + "visits", timeout=5) as response:
        counts.append(json.load(response)["visits"])
assert counts == [1, 2, 3], counts
print("Visits by ordinal:", counts)
PY
}
for i in 0 1 2; do
  kubectl exec "counters-$i" -c python -- python -c '
import json, os, socket
from pathlib import Path
assert Path("/work/owner").read_text().strip() == socket.gethostname()
assert Path("/work/verified").read_text() == json.loads(Path("/config/config.json").read_text())["sha256"]
assert os.environ["VISITS_DB"] == "/data/visits.sqlite3"
print(socket.gethostname(), "verified asset bytes:", Path("/work/moscow.svg").stat().st_size)'
done
check_counts write

revisions() {
  kubectl get pods counters-0 counters-1 counters-2 -o jsonpath='{.items[*].metadata.labels.revision}'
}
helm upgrade counters experiments/replicas --set revision=next
test "$(revisions)" = 'initial initial initial'
kubectl delete pod counters-1 --wait
kubectl wait --for=create pod/counters-1 --timeout=60s
kubectl wait --for=condition=Ready pod/counters-1 --timeout=90s
test "$(revisions)" = 'initial next initial'
echo "OnDelete: $(revisions)"
check_counts read
helm upgrade counters experiments/replicas --set revision=final,strategy=RollingUpdate
kubectl rollout status statefulset/counters --timeout=150s
test "$(revisions)" = 'final final final'
echo "RollingUpdate: $(revisions)"
check_counts read
