# Paired API benchmark

Three 30-second k6 trials ran against the two local Compose containers with
monitoring enabled. Each iteration sent one request to each `/api/time`
endpoint in parallel. The rate was 20 pairs per second. k6 validated the
service name, timezone, time format and HTTP status. The endpoint avoids the
SQLite write that a Flask page view would trigger.

Run `make observe`, then `make benchmark` with k6 v2.4.0 installed.
The runner saves a fresh report per trial in `build/`. Measurements below
come from a Linux amd64 workstation, Docker 29, and the [tested source](https://github.com/Ali12hamdan/clockwork-delivery/tree/e46eee8a3132d4328031d8ab5ea4d03854b9e674).

| Trial | Requests | Flask median | Flask p95 | Go median | Go p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Run 1](results/trial-1.json) | 1202 | 1.71 ms | 2.29 ms | 0.79 ms | 1.11 ms |
| [Run 2](results/trial-2.json) | 1202 | 1.66 ms | 2.28 ms | 0.71 ms | 1.06 ms |
| [Run 3](results/trial-3.json) | 1202 | 1.64 ms | 2.33 ms | 0.71 ms | 1.02 ms |

All 3,606 responses passed. No iterations were dropped. Both services
met the local 100 ms p95 budget. These are HTTP request durations at one fixed
load. They exclude DNS and connection setup. They do not measure capacity,
internet latency or performance at saturation.
