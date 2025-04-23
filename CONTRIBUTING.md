# Contributing to Clockwork Delivery

Start from `main`. Keep a change focused and include a test that would fail
without it. A useful bug report gives the command, expected and actual
behavior, and tool versions. Remove local credentials, hostnames and state
files from logs.

## Choose a check

| Change | Commands |
| --- | --- |
| Python or Go | `make setup lint test` and `make up smoke` |
| Logging, metrics or tracing | `make observe telemetry` |
| Service failure behavior | `make recovery` on an isolated local stack |
| Kubernetes | `make chart cluster secrets` and `make gitops` on Linux amd64 |
| Terraform or Ansible | `make terraform yandex ansible policy` |
| Dependencies | `docker compose build` and `make images scan` |
| IPFS | `make peers` |
| Portfolio | `make site` and `python3 -m http.server 8000 --bind 127.0.0.1 --directory build/site-public` |

The [workflow](.github/workflows/verify.yml) records the tool versions.
Check the [operations guide](docs/operations.md) for ports before running
local tests. The recovery drill deliberately stops the Go service. Each
cluster check creates and deletes a dedicated kind cluster.

## Before opening a pull request

- Explain the observable effect and list the checks you ran.
- Include a screenshot for a visual change. For measurements, include the
  workload and raw results. Keep historical measurements tied to their source.
- Run `git diff --check`. Keep state, local inventories, tokens and provider
  caches out of commits.
- Refresh the runtime and development pins together after changing a
  `.in` file in `services/python`. With uv installed, run the following there.

```sh
uv pip compile --no-header --python-version 3.12 requirements.in -o requirements.txt
uv pip compile --no-header --python-version 3.12 -c requirements.txt dev.in -o dev.txt
```

After a Go dependency change, run `go mod tidy` in `services/go`. Review
Dependabot pull requests using the same checks as manual updates.
