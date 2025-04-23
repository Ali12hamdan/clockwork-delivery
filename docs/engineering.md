# Engineering walkthroughs

Sixteen design questions follow the two clocks from a route test to a distributed site. Each entry links to an original snapshot and a way to examine the current implementation. Recorded results describe individual runs.

[Build](#build) · [Provision](#provision) · [Observe](#observe) · [Deploy](#deploy) · [Distribute](#distribute)

Start with [local setup](operations.md). The [implementation history](provenance.md) maps the original branches and explains the presentation dates. The [trace replay](incidents/dependency-outage.md), [load trials](../benchmarks/results.md) and [rollback](kubernetes.md#gitops-and-rollback) are later extensions.

## Build

### Which requests should count as visits?

The first Flask test checked that the Moscow clock page loaded. A second implementation in Go made it possible to compare the same behavior in two languages.

Both services count home-page GETs and ignore health checks. In the Flask concurrency test, eight workers send 40 requests and the database must record exactly 40 visits.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/e0298197bbb9d2dbd4eedf964a85f82b2996706b/app_python/test_app.py) · [Current implementation](../services/python/test_app.py) · `make test`

### How much does the runtime image add?

The initial Docker work covered non-root execution and Docker Hub publishing. Later builds explored distroless Python and Go images.

With identical Go binaries, scratch saved 3,115,520 bytes in a local filesystem export. Both containers passed their own HTTP health checks.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/c1aaf3b2566f0f4d0a8217c12401b6da45dd231b/app_python/DOCKER.md) · [Current implementation](images-and-ci.md) · `make images`

### What should stop a release?

The first Python workflow included pip caching, tests, Snyk checks and steps to publish images to Docker Hub.

Verification now checks both services, their containers and their infrastructure. A tagged release needs a successful run for that revision before publishing images and dependency inventories to GHCR.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/18fc13512dbbd1b5846cee4a0eff8b693c2f3b30/.github/workflows/py-ci.yml) · [Current implementation](../.github/workflows/verify.yml) · `make up scan`

## Provision

### How do you test infrastructure without a cloud account?

The Terraform work covered Docker, AWS, importing an existing GitHub repository and managing teams. The archived AWS output records one resource added.

CI creates, probes and destroys a Docker workload. AWS and GitHub use mocked plans. A separate Yandex Cloud example adds two plan tests. An earlier Yandex deployment could not be verified.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/39c351a7f53449ffb822cd0375ca34d8d4484774/terraform/learn-terraform-github-teams/main.tf) · [Current implementation](infrastructure.md) · `make terraform yandex`

### How does a clean host become a Docker host?

The original Ansible role handled installation, Docker users, daemon settings and startup. EC2 tags supplied a dynamic inventory. One recorded setup run reported 21 tasks OK and zero changes.

The Ubuntu role installs Compose and starts Docker at boot. The deployment uses privilege escalation and leaves group membership with the operator. Local checks need no SSH access.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/tree/b839691fb74b452014cc6e27366e597506b8283f/ansible/roles/docker/tasks) · [Current implementation](../infra/ansible/roles/docker/tasks/main.yml) · `make ansible`

### How can one rollout serve different hosts?

The Python rollout used task blocks, a Docker dependency, tags, a Jinja2 Compose template and optional cleanup. The report recorded eight changes and zero failures.

Both services share one Compose file. Ansible renders host ports and checks the loopback bindings locally. An explicit retire tag removes the containers while keeping the database.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/tree/9357b58109fab87333ee5bb595c3eb1a50cc3f8a/ansible/roles/web_app_python) · [Current implementation](infrastructure.md#rollout-controls) · `make ansible`

## Observe

### Which logs belong in Grafana?

Promtail originally read Docker container logs across the host and forwarded them to Loki. Grafana provided a place to search those streams.

Only the clock services now forward syslog to Alloy. The telemetry check sends a fresh page request to each service and finds both access logs through Grafana. Collector logs rotate locally.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/1deea8e43b612f662c4824ab11c0ca69dfc42e04/monitoring/promtail.yml) · [Current implementation](../observability/config.alloy) · `make observe telemetry`

### What if a collector stops responding?

The original Prometheus configuration monitored the Python application, Grafana, Loki, Promtail and Prometheus itself.

The second Grafana dashboard tracks seven scrape targets and five monitoring processes. Its queries run in CI alongside log and trace checks.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/76f94e5ea35be687026321a25dcf7e5f165575fb/monitoring/prometheus.yml) · [Current implementation](operations.md#monitor-the-monitoring-stack) · `make observe telemetry`

### What does cluster health look like beyond the application?

The kube-prometheus-stack report recorded 18 running pods and 29 running containers. The dashboards covered node CPU, memory and kubelet activity.

Clockwork includes a ServiceMonitor and a guide to pod-level queries. A new three-step initialization check downloads, verifies and labels an asset before the server starts.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/2d4345b3f7619ab0a6b5de64f6571be0e810329b/k8s/15.md) · [Current implementation](kubernetes.md#inspect-raw-resources-and-cluster-load) · `make cluster`

## Deploy

### How does traffic reach the right pod?

The first manifests used separate Go and Flask Deployments and Services, with Ingress routing to Go. The recorded cluster showed three running replicas for each service.

The chart renders raw YAML with named ports and selectors. Flask now owns a persistent volume. Go keeps a separate Deployment so its replica count can change independently.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/tree/8af0c7fc786dd7c7347e7547260d50ac11567769/k8s) · [Current implementation](../deploy/chart/templates/network.yaml) · `make render`

### What should happen before and after a Helm install?

Separate charts used pre-install and post-install hooks, hook cleanup policies and a shared library. The recorded probe pods completed successfully.

The experiment checks Go before installation and waits for Flask through service DNS afterward. A library chart supplies the shared non-root policy. Helm removes successful probes.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/450d70ba674a604fbdf46db8b58597eabc5a2569/k8s/helm/HELM.md) · [Current implementation](../experiments/replicas/templates/hooks.yaml) · `make cluster`

### Can the workload read the intended secret?

The original work combined encrypted Helm values, Kubernetes Secrets, Vault authentication, injection and resource limits.

A disposable run encrypts and decrypts a generated marker using SOPS. A second check authenticates through a service account and verifies the injected file inside the Flask container without printing the value.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/tree/9084e4b3a9086c0b6378009f874db0aa1590e006/k8s/helm) · [Current implementation](secret-delivery.md) · `make secrets`

### When should configuration be a file?

The original charts mounted JSON from a ConfigMap and also supplied configuration through the environment.

The initialization chain reads the expected asset digest from mounted JSON. Flask gets its database path through an environment variable. Three pods each verified a 3,239-byte download in the local run.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/317b61706ba3a518e423c184c3e4489ee1708251/k8s/12.md) · [Current implementation](../experiments/replicas/templates/counters.yaml) · `make cluster`

### Who repairs a change made outside Git?

The Argo CD setup used development and production manifests. The original walkthrough explored manual replica changes and pod deletion.

In a disposable cluster, Argo CD corrected the live replica setting from three to one without a manual sync. A separate rollback restored one ready replica while preserving the original visit.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/dcecfee6d82f6a64594d7b4e73f8758e1992533c/k8s/13.md) · [Current implementation](kubernetes.md#rollback-and-drift-are-different-tests) · `make gitops`

### Why keep a single writer for page views?

The parallel StatefulSet experiment used stable pod DNS, independent storage and two update strategies. Each volume retained a different visit count.

The new rehearsal sends one, two and three requests to specific pods. Those three totals survive both OnDelete and RollingUpdate. The release uses a single SQLite writer to keep one consistent total.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/a354c637bbc4936d89f88d2e58cd0218a87ed1c7/k8s/14.md) · [Current implementation](kubernetes.md#why-three-healthy-replicas-can-give-three-different-totals) · `make cluster`

## Distribute

### Can another node retrieve the same website?

The original IPFS record shows a gateway, peer inspection, bandwidth measurements, an upload and a content identifier. A separate Fleek deployment could not be verified.

Two isolated Kubo nodes reproduced the offline CID. The reader fetched all four files through its gateway and compared every byte. This test makes no public pinning request.

[Original work](https://github.com/Ali12hamdan/devops-delivery-platform/blob/25867c901d4078ab436ee287595c6fdeaf8fe509/ipfs/submission2.md) · [Current implementation](operations.md#retrieve-the-site-through-a-second-node) · `make peers`
