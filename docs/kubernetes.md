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

## Why three healthy replicas can give three different totals

`make cluster` also installs an isolated [experiment chart](../experiments/replicas)
on the same Linux amd64 kind node. It keeps the release chart's single writer
intact. Each experimental Flask pod owns one claim. A client reaches them
individually through the headless Service at `counters-0.counters:5000`,
`counters-1.counters:5000` and `counters-2.counters:5000`.

1. The [pre-install hook](../experiments/replicas/templates/hooks.yaml)
   checks the existing Go service. The post-install hook waits for a new
   Flask endpoint. A bounded retry handles the delay before DNS sees a ready
   endpoint. Helm deletes successful probes.
2. A [library chart](../experiments/replicas/charts/runtime/templates/_policy.tpl)
   shares a non-root runtime policy between hooks, initializers and servers.
   The [StatefulSet](../experiments/replicas/templates/counters.yaml) starts
   three pods in parallel. Inside each pod the initializers run in order.
3. BusyBox downloads the skyline from Go with `wget`. Python checks its digest
   against a mounted [JSON file](../experiments/replicas/files/config.json).
   A final initializer records the pod identity. The application gets its
   database path from a second ConfigMap key through the environment.
4. The client sends one, two and three page requests to the respective pods.
   The two updates below change a revision label on the pod template.

| Checkpoint | Pod revisions in ordinal order | Visits |
| --- | --- | --- |
| First install | initial, initial, initial | 1, 2, 3 |
| OnDelete after updating the template | initial, initial, initial | No replacement |
| After removing pod 1 | initial, next, initial | 1, 2, 3 |
| RollingUpdate complete | final, final, final | 1, 2, 3 |

In the local run, each pod verified a 3,239-byte asset. The counters survived
replacement and stayed independent. A request to a load-balanced replica
could therefore show a lower total than the previous request. That observation
motivates the [storage decision](decisions/001-storage.md).

### Inspect raw resources and cluster load

`make chart` renders three files under `build/`. Compare `clock.yaml` and
`counters.yaml` for the different Service selectors, storage and update
policies. The [original handwritten resources](https://github.com/Ali12hamdan/devops-delivery-platform/tree/8af0c7fc786dd7c7347e7547260d50ac11567769/k8s)
show how the Services, Deployments and Ingress were first composed.

For an interactive cluster with kube-prometheus-stack installed, enable
`monitoring.enabled` and set `monitoring.labels.release` to match the
Prometheus selector. Use these queries in Grafana Explore, adjusting the
namespace and job labels to your installation.

| Signal | PromQL |
| --- | --- |
| Running pods | `sum(kube_pod_status_phase{namespace="default",phase="Running"})` |
| Container memory by pod | `sum by (pod) (container_memory_working_set_bytes{namespace="default",container!="",container!="POD"})` |
| CPU cores by pod | `sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="default",container!="",container!="POD"}[5m]))` |

The [original cluster dashboard report](https://github.com/Ali12hamdan/devops-delivery-platform/blob/2d4345b3f7619ab0a6b5de64f6571be0e810329b/k8s/15.md)
records 18 running pods and 29 running containers. These figures describe
that cluster. The kind check uses Kubernetes readiness and HTTP requests
and does not install a monitoring operator.

## Rollback and drift are different tests

The final phase of `make gitops` enables `automated.selfHeal` on the temporary
application after the rollback. It changes the live Deployment's desired
replica count with kubectl and waits for Argo CD to restore it. The script
issues no sync during this phase. Pruning stays disabled.

| Action | Observation in the local rehearsal |
| --- | --- |
| Roll back the previous Helm override | Two ready Go replicas returned to one. The visit count stayed at one. |
| Change live desired replicas from one to three | Argo CD restored the declared count of one. The Deployment reported ready and the visit count stayed at one. |

This measures correction of a configuration change. It makes no claim that
three replicas became ready before reconciliation. Kubernetes itself handles
a deleted pod when the Deployment specification has not changed.

The [original sync experiment](https://github.com/Ali12hamdan/devops-delivery-platform/blob/dcecfee6d82f6a64594d7b4e73f8758e1992533c/k8s/13.md)
examined both events. Its production manifest enabled automatic sync.
The current rehearsal explicitly enables self-healing while the published
development and production ApplicationSet retains manual approval.
