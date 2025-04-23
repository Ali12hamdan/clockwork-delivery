[![Clockwork Delivery by Ali Hamdan](site/social.png)](https://ali12hamdan.github.io/clockwork-delivery/)

# Clockwork Delivery

[![Verify](https://github.com/Ali12hamdan/clockwork-delivery/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/Ali12hamdan/clockwork-delivery/actions/workflows/verify.yml)
[![Release](https://img.shields.io/github/v/release/Ali12hamdan/clockwork-delivery)](https://github.com/Ali12hamdan/clockwork-delivery/releases/latest)
[![License](https://img.shields.io/badge/license-MIT-396059.svg)](NOTICE.md)

**What keeps working when a dependency fails?** Flask and Go each serve
the time in Moscow. Flask also records visits in SQLite and calls Go to
compare their clocks. During a controlled outage, that comparison returned
502 while Flask's own clock stayed available.

[**Explore the live demo**](https://ali12hamdan.github.io/clockwork-delivery/) ·
[**16 engineering walkthroughs**](docs/engineering.md) ·
[Download the release](https://github.com/Ali12hamdan/clockwork-delivery/releases/latest)

The public demo runs a browser clock and replays recorded traces and measurements.
Run the stack locally to send live requests and inspect the resulting telemetry.

## Verified behavior

| Experiment | Observation | Reproduce it |
| --- | --- | --- |
| [Argo CD rollback](docs/kubernetes.md#gitops-and-rollback) | Go scaled from 1 to 2 ready replicas and back to 1. The Flask visit count stayed at 1. | `make gitops` |
| [Dependency outage](docs/incidents/dependency-outage.md) | The alert fired after 71.5 s. The comparison recovered at 71.9 s and the alert cleared at 81.9 s. | `make recovery` |
| [Three k6 trials](benchmarks/results.md) | 3,606 valid local API responses and zero dropped iterations at 20 request pairs per second. | `make benchmark` |
| [Storage durability](docs/kubernetes.md) | A new Python pod read the same visit count from its persistent volume. | `make cluster` |

## Engineering walkthroughs

Explore [all 16 design questions](docs/engineering.md) with the original
source, the current implementation and a command to reproduce each check.

| Area | One result to investigate |
| --- | --- |
| [Build and CI](docs/engineering.md#build) | The same Go binary passed health checks in scratch and distroless images. The exported filesystems differed by 3.1 MB. |
| [Terraform and Ansible](docs/engineering.md#provision) | A local preview verified both host port mappings without SSH access. |
| [Observability](docs/engineering.md#observe) | [Seven scrape targets](docs/images/collectors.png) reported healthy, including the monitoring services themselves. |
| [Kubernetes and security](docs/engineering.md#deploy) | A [Vault agent](docs/secret-delivery.md) delivered a generated value to Flask. Three independent counters retained their totals across two update strategies. |
| [IPFS](docs/engineering.md#distribute) | A second node retrieved all four files through its HTTP gateway and matched every byte. |

## Run locally

Use Docker Compose, GNU Make and Python 3.12. To run the published Linux
amd64 images without compiling either service, use `make release-up smoke`
in place of `make up smoke`.

```sh
git clone https://github.com/Ali12hamdan/clockwork-delivery.git
cd clockwork-delivery
make up smoke
curl -fsS localhost:5000/api/compare
```

Open [Flask](http://127.0.0.1:5000) and [Go](http://127.0.0.1:8080).
Each serves `/api/time`, `/healthz` and `/metrics`. Only a home-page GET
adds a page view. Flask exposes the durable total at `/visits`.

## Follow one request

```sh
make observe telemetry
python3 scripts/check_trace.py
```

The trace check prints a direct link to [Jaeger](http://127.0.0.1:16686).
Inspect the Flask server span, the HTTP client span and the Go server span.
Use [Grafana](http://127.0.0.1:3000/d/moscow-clock) for metrics and access logs.

```mermaid
flowchart LR
    Client -->|GET /api/compare| Flask
    Flask -->|GET /api/time| Go
    Flask -->|page visits| DB[("SQLite")]
    Flask -->|OTLP| Jaeger
    Go -->|OTLP| Jaeger
    Flask -->|metrics| Prometheus
    Go -->|metrics| Prometheus
    Jaeger --> Grafana
    Prometheus --> Grafana
```

<details>
<summary>View the dashboard and request walkthrough</summary>

![Grafana with scrape health, request rates and Loki access logs](docs/images/dashboard.png)

![Live requests to Flask, Go and the monitoring stack](docs/images/demo.gif)

</details>

Run `make traffic` to populate the charts, or `make recovery` to deliberately
stop and restore Go. Finish with `make down`. The Flask volume remains available.

## Delivery and design

The [verification workflow](.github/workflows/verify.yml) runs five jobs.
They cover service tests and race detection, infrastructure, scanned containers,
Kubernetes persistence, Vault injection and Argo CD recovery. The [release workflow](docs/releases.md)
publishes the tested images to GHCR with checksums and dependency inventories.

| Question | Implementation | Decision |
| --- | --- | --- |
| Why does only Go scale? | [Helm chart](deploy/chart) | [Storage ownership](docs/decisions/001-storage.md) |
| How can a healthy service return 502? | [Trace check](scripts/check_trace.py) | [Dependency boundaries](docs/decisions/002-tracing.md) |
| How does a release reach a cluster? | [ApplicationSet](deploy/argocd.yaml) | [Promotion and rollback](docs/decisions/003-promotion.md) |

[Operations and offline IPFS demo](docs/operations.md) ·
[Terraform and Ansible](docs/infrastructure.md) ·
[Security checks](SECURITY.md) · [Contributing](CONTRIBUTING.md) ·
[Project history](docs/provenance.md) · [Attribution](NOTICE.md)
