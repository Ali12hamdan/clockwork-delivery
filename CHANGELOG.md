## Unreleased

- Added 16 [engineering walkthroughs](docs/engineering.md) with original
  snapshots, current implementations and reproduction commands.
- Added a Go image comparison, a templated Ansible preview and mock Yandex
  networking checks.
- Added a seven-target Grafana dashboard and an isolated IPFS gateway test.
- Rehearsed Helm hooks, ordered initialization, per-pod state, encrypted
  Secrets, Vault injection and Argo CD self-healing in disposable clusters.

## v1.0.0

Clockwork Delivery pairs a stateful Flask clock with a stateless Go clock.
The release packages Linux amd64 images, CycloneDX inventories, digest-pinned
Helm overrides and SHA-256 checksums.

- Trace `GET /api/compare` from Flask to Go in Jaeger.
- Verify a Kubernetes rollout and Argo CD rollback with `make gitops`.
- Repeat the k6 benchmark with `make benchmark`.
- Exercise Prometheus alerting with `make recovery`.
- Run the local image and Terraform checks with `make scan policy`.

Download the two `.tar.gz` files and `SHA256SUMS` to use the portable images.

```sh
sha256sum --check --ignore-missing SHA256SUMS
docker load -i clockwork-python.tar.gz
docker load -i clockwork-go.tar.gz
```

For the full local stack, start from the tagged checkout and run `make up smoke`.
See [the project](https://github.com/Ali12hamdan/clockwork-delivery) for
deployment notes and the measured results.
