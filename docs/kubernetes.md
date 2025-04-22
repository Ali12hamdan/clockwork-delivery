# Kubernetes delivery

The [Helm chart](../deploy/chart) deploys both images together. It keeps
service names, target ports, selectors and probes in one place. Render the
same templates for plain Kubernetes manifests, a local Helm release or an
Argo CD deployment.

```mermaid
flowchart LR
    Client --> P["Python Service · 80"]
    Client --> G["Go Service · 80"]
    P --> S["StatefulSet · 5000"]
    S --> V[("SQLite · PVC")]
    G --> D["Deployment · 8080"]
    H["Optional HPA"] -.-> D
    M["Optional ServiceMonitor"] -.-> P
    M -.-> G
```

## Reproduce the persistence check

Use Docker, Helm 3, kind, kubectl and kubeconform. The
[CI installer](../.github/scripts/kube-tools.sh) lists the versions and checksums
used on Linux amd64.

```sh
make chart
make cluster
```

`make chart` checks the default and production values and validates the
rendered resources against Kubernetes 1.35 schemas. `make render` alone writes
plain YAML to `build/clock.yaml`, omitting Helm test hooks.

`make cluster` builds the images, creates a disposable kind cluster with its
own kubeconfig, loads both images and installs the chart. The
[Helm test](../deploy/chart/templates/test.yaml) calls each time API using
service DNS. The [cluster script](../scripts/cluster.sh) requests one Flask
page, records the count, deletes the Python pod and waits for a new one. It
compares the two counts and removes its cluster on exit.

A local run produced this output. Times vary on each run.

```text
POD LOGS: clock-test
python 15:49:16
go 15:49:16

Visits survived pod replacement: {"visits":1}
```

## Explore a release

For an interactive session, first set `KUBECONFIG` to a dedicated scratch
path. The following commands create a separate local cluster.

```sh
export KUBECONFIG="$(mktemp -d)/config"
docker compose build
kind create cluster --name clocks
kind load docker-image --name clocks clockwork-python:local clockwork-go:local
helm install clock deploy/chart --wait
helm test clock --logs
kubectl get pods,svc,pvc
kubectl port-forward service/clock-python 8000:80
```

Open [the Python page](http://127.0.0.1:8000), stop the forward with Ctrl+C,
then try `kubectl port-forward service/clock-go 8001:80`. Finish with
`kind delete cluster --name clocks`. Deleting this cluster discards its local
volumes.

## Workload choices

- **Flask** owns one SQLite database. A headless Service provides stable
  identity and the StatefulSet reuses its claim across pod replacement. An
  init container checks that the mounted directory is writable by UID 10001.
  A ConfigMap supplies `VISITS_DB`. A shared transactional database would be
  needed to preserve one total across multiple independent writers.
- **Go** keeps a per-process request counter. The
  [production profile](../deploy/chart/values-prod.yaml) sets the autoscaler
  range to 2–8 replicas. CPU-based scaling needs a metrics provider.
- **Routing** defaults to ClusterIP. Set `ingress.enabled=true` and configure
  the ingress class, hostnames and TLS policy for your environment before
  exposing a release. The chart supplies no public DNS or certificates.
- **Monitoring** can emit a ServiceMonitor when `monitoring.enabled=true`.
  Install the Prometheus Operator CRDs and set `monitoring.labels` to match
  your Prometheus selector. The Compose dashboard uses its own job labels.
- **Vault** is an optional file-injection example. It requires a working
  injector, a role bound to the release's Python service account and a
  permitted path. Set `vault.enabled`, `vault.role` and `vault.path` together.
  The clock has no need to read or display the injected file. This option
  enables service account token mounting for that workload only.

## GitOps and rollback

Use `make gitops` on Linux amd64 with Docker, Git, curl, kind, kubectl and
the Argo CD 3.6.7 CLI. See [the installer](../.github/scripts/kube-tools.sh)
for the versions used on the GitHub runner. The [rehearsal](../scripts/gitops.sh)
builds local images and installs Argo CD Core into its own disposable cluster.
Main-branch CI reads this public repository at the exact tested Git revision.
Other runs serve a temporary read-only mirror on the Docker kind bridge
using port 19418. Run from a public checkout with a clean working tree.

1. Sync the chart and wait for one healthy Go replica and the Flask StatefulSet.
2. Save the Argo CD deployment history ID and record one Flask visit.
3. Override `go.replicas`, sync, then wait for two ready Go pods.
4. Roll back to the saved history ID. Remove the override so the declared
   source also points to the restored configuration.
5. Check that the visit count is unchanged and that both clocks still answer.

The [first hosted rehearsal](https://github.com/Ali12hamdan/clockwork-delivery/actions/runs/52536651817)
completed all five steps. The test only changes a replica count. A data
migration would need its own recovery procedure.

## Environment promotion

The [ApplicationSet](../deploy/argocd.yaml) generates `clock-dev` and
`clock-prod` in separate namespaces. Both track `main`. Their
[development](../deploy/chart/values-dev.yaml) and
[production](../deploy/chart/values-prod.yaml) files select release images
by digest. The chart defaults remain local for the isolated tests above.

For an existing Argo CD installation, review the project permissions, storage
class and destination before applying the ApplicationSet. Synchronization is
manual. Review the dev diff, sync and verify before promoting the same digests
to production. Revert the promotion commit in Git after any emergency rollback.
See [release verification](releases.md) for image provenance. No shared
production cluster is connected to this repository.
