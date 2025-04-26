# Running and observing the clocks

The local stack uses GNU Make, Docker with Compose v2 or newer and Python 3.12
with a timezone database. Run these commands from the repository root. The
services bind to loopback. A first build needs internet access to pull images
and Python packages.

```sh
make up
make smoke
make observe
make telemetry
```

Open [Flask](http://127.0.0.1:5000), [Go](http://127.0.0.1:8080),
[Grafana](http://127.0.0.1:3000/d/moscow-clock) or
[Prometheus](http://127.0.0.1:9090/targets). If an application port is occupied,
export `PYTHON_PORT` or `GO_PORT` before starting the stack. The monitoring
overlay also reserves ports 3000, 9090 and UDP 1514, plus 16686 for Jaeger.

![Live API, persistent visits and monitoring checks](images/demo.gif)

The recording uses the default ports. With curl, DejaVu Sans Mono and
[agg](https://github.com/asciinema/agg) installed, `make recording` writes a new
capture to `build/demo.gif`. It runs the requests shown and pauses between them
for readability.

## Follow one request

| Request | Flask | Go | Side effect |
| --- | --- | --- | --- |
| `GET /` | HTML with visit count | HTML | Increments the service counter and writes an access log |
| `GET /api/time` | JSON | JSON | Reads the server clock |
| `GET /healthz` | JSON | JSON | Checks HTTP availability |
| `GET /metrics` | Prometheus text | Prometheus text | Reads the process counter |
| `GET /api/compare` | JSON with trace ID | 404 | Fetches Go time and compares samples |\n| `GET /visits` | JSON | 404 | Reads Flask's persistent total |

The HTML contains a server-rendered time in `Europe/Moscow`. JavaScript advances
that sample using elapsed time. Reloading fetches a new sample. The visit
counter measures page requests, so leaving a tab open adds no traffic.

```sh
curl -fsS localhost:5000/visits
curl -fsS -o /dev/null localhost:5000/
curl -fsS localhost:5000/visits
curl -fsS localhost:5000/metrics | grep '^app_requests_total '
```

Only a home-page GET increments the counters. Prometheus starts from zero
after a process restart. SQLite retains the Flask total in a named volume.
One Gunicorn process uses four threads and a transaction per visit. A
concurrency test checks that forty requests across eight threads lose no updates.
Run `make smoke` without competing page views because it checks exact deltas.

## Trace a comparison

With the monitoring stack running, call `curl -fsS localhost:5000/api/compare`.
The JSON returns two independently sampled times and a `trace_id`. The clock
can cross a second between samples. Search for the ID at
[Jaeger](http://127.0.0.1:16686) or run `python3 scripts/check_trace.py`
for a verified direct link. Allow a few seconds for the batch exporters.

The [interactive replay](https://ali12hamdan.github.io/clockwork-delivery/#trace)
uses real durations from the outage drill. The [recordings](evidence/traces.json)
contain only IDs, service names, span names and relative microsecond timings.

## Read the dashboard

![Grafana with scrape health, total requests, rates and Loki access logs](images/dashboard.png)

Run `make traffic` to populate the charts. It sends small waves of requests
for roughly three minutes, then prints the median and 95th percentile of
client-observed response times. Each sample includes a new loopback connection
and the entire page response. The two traffic patterns intentionally differ so
both curves are easy to see. Use the timings to inspect this local run only.

| Question | Query | Expected result |
| --- | --- | --- |
| Is the scraper reaching each app? | `up{job=~"go\|python"}` | Two series with value 1 |
| How fast are pages being requested? | `rate(app_requests_total[1m])` | Per-second rate for each service |
| Which requests reached Flask? | `{job="clock",service="python"} \|= "GET / 200"` | Matching Loki entries |

The Compose overlay sends only the clock containers' syslog messages to
Alloy. Loki and Alloy stay on the Compose network apart from the loopback
UDP listener. UDP can lose events, especially during startup. The metrics
counter is the better source for totals. Grafana allows local anonymous viewing.
Use the stack on a trusted workstation with a local Docker daemon.

## Try a failure and recover

Run `make recovery` to repeat the [timed outage](incidents/dependency-outage.md)
on the local monitoring stack. For a manual exercise, stop the Go container with
`docker compose stop go`. Check the [targets](http://127.0.0.1:9090/targets)
and [alerts](http://127.0.0.1:9090/alerts). After one minute of missed
scrapes, `ClockUnavailable` fires. It tracks scrape reachability. No external
notifications are configured. Run `make observe telemetry` to recover and
verify the metrics, logs and distributed trace.

Use `make down` to stop both profiles. The visit volume remains available for
the next start. Treat the monitoring data as disposable.

## Test or run the services directly

Install Python 3.12 with venv support, Go 1.26 or newer and a C compiler for
the race detector. Docker Compose is used for the configuration check.

```sh
make setup
make lint test
(cd services/python && ../../.venv/bin/python app.py)
# In another terminal
(cd services/go && go run .)
```

Both services resolve their shared assets relative to their service directory.
The direct Go server listens on all interfaces. Prefer Compose for loopback-only
access. The direct Flask run stores visits under `services/python/data/`.

## Preview the public site

Run `make site` followed by `python3 -m http.server 8000 --bind 127.0.0.1 --directory build/site-public`.
The clock runs in the browser. The interactive views use stored k6 measurements
and sanitized traces. The [Pages workflow](../.github/workflows/pages.yml)
deploys only this static directory. It exposes no collector or admin endpoint.

## Verify the IPFS edition

`make ipfs` copies the [standalone page](../deploy/ipfs/index.html) and its
assets into `build/site/`, starts Kubo with networking disabled, adds the
directory, retrieves all four files and compares their bytes. The CID is saved
to `build/site.cid`. The temporary node exits at the end of the run. There is
no external pin or public gateway dependency.

Open `build/site/index.html` directly. It uses the browser's timezone data
to display Moscow and local time. No HTTP service or visit database is required.

## Monitor the monitoring stack

The [collector dashboard](http://127.0.0.1:3000/d/clock-stack) helps
distinguish a missing metric from a service outage. In this run, Prometheus
reached both clocks and all five monitoring processes.

![Seven successful scrapes, scrape latency and resident memory by process](images/collectors.png)

| Question | Query | Interpretation |
| --- | --- | --- |
| Which endpoints respond? | `up` | One series per job. A successful scrape only proves that the metrics endpoint responds. |
| Is the scraper slowing down? | `scrape_duration_seconds` | Compare the time to read each endpoint over the same window. |
| Which process uses the most memory? | `process_resident_memory_bytes or otelcol_process_memory_rss_bytes` | Five collector series. Jaeger exposes the OpenTelemetry metric. |

The [telemetry check](../scripts/check_observability.py) executes the
dashboard queries through Grafana, checks the exact job names and then looks
for fresh application logs. The earlier configuration used
[Promtail](https://github.com/Ali12hamdan/devops-delivery-platform/blob/1deea8e43b612f662c4824ab11c0ca69dfc42e04/monitoring/promtail.yml)
to read container logs across the host. This setup limits forwarding to the
two services. Each monitoring container uses Docker's local driver with
three 10 MB files for diagnostics. Alloy's metrics listener stays on the
Compose network.

## Retrieve the site through a second node

Run `make peers`. The [gateway experiment](../scripts/peers.sh) first runs
the offline check and then starts two new Kubo nodes on an internal Docker
network. There are no published ports or public bootstrap peers. Only the
origin receives the files. The reader connects to that one peer and fetches
every file through its own loopback HTTP gateway.

| Observation | Local run |
| --- | --- |
| Connected peers seen by the reader | 1 |
| Responses identical to the originals | 4 of 4 |
| Reader traffic including protocol overhead | 8.5 kB in, 2.3 kB out |

Both builds produced the following CID for this version of the assets.

```text
bafybeidquezhk7eoo3stf26vrjmxotfy2ot654kviifbxrznkjesuuuzuq
```

Traffic varies with timing and peer negotiation. Changing a file can change
the CID. The script discards both repositories on exit.

The [earlier gateway investigation](https://github.com/Ali12hamdan/devops-delivery-platform/blob/25867c901d4078ab436ee287595c6fdeaf8fe509/ipfs/submission2.md)
documented a Web UI upload, peer inspection, bandwidth and public gateway
access. No Fleek deployment record was available. The local CID proves
content identity and carries no guarantee of public availability.

## Maintain the portfolio

Edit [the walkthroughs](engineering.md) once for GitHub and the live site.
Each third-level heading has two short paragraphs followed by a pinned
source link, a local implementation link and a Make command. The site build
checks the 16 distinct source commits, local paths, section anchors and Make
targets. Run `make site` before submitting a change. The interactive page
serves static HTML and never runs the displayed commands.
