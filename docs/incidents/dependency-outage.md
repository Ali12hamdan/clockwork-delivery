# A failed Go dependency

This was a deliberate local exercise on the Compose stack. Only Go was stopped.
Flask kept serving its own clock. The cross-service comparison failed because
it depends on an HTTP call to Go.

## What happened

| Elapsed | Observation |
| ---: | --- |
| 0.4 s | Go stopped. `/api/compare` returned 502. Flask `/healthz` still returned 200. |
| 11.4 s | Prometheus marked `ClockUnavailable` pending. |
| 71.5 s | The alert began firing after its one-minute hold. |
| 71.9 s | Go restarted. A fresh comparison request succeeded. |
| 81.9 s | The alert cleared on a subsequent evaluation. |

The failure was immediately visible to a client. An operator watching only
Flask's liveness endpoint would have missed it. The alert measures scrape
availability, so its recovery lagged the client by ten seconds in this run.
These intervals depend on scrape and rule evaluation timing.

## Reproduce and recover

From a local checkout, start with `make observe telemetry`. Use `make recovery`
to stop only the Go service, verify the failure and watch the rule transition.
The [script](../../scripts/recovery.py) restarts Go in a `finally` block. If
the process is interrupted before cleanup, run `make observe telemetry` again.

Inspect [Prometheus alerts](http://127.0.0.1:9090/alerts). For the underlying
failure, look up the `trace_id` from a 502 response in [Jaeger](http://127.0.0.1:16686).
A failed client span with no downstream span indicates a failure before Go
handled the request. The successful path includes both services.

## Follow-up

Keep independent liveness probes so a dependency outage cannot cause a
restart loop. Check the user-facing path separately. The automated telemetry
test now verifies the parent-child relationships in a real comparison trace.
