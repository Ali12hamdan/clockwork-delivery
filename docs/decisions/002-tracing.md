# 002 · Trace an explicit dependency

**Accepted** · [Client](../../services/python/comparison.py) · [Trace test](../../scripts/check_trace.py)

## Problem

Two healthy scrape targets cannot tell us whether a user-facing request
successfully crossed the service boundary. A dependency on the main clock
page would also turn a Go outage into a Flask outage.

## Decision

Keep both home pages independent. Add a comparison route to Flask with a
two-second timeout on its internal call to Go. Pass the W3C trace context
and export spans over OTLP/HTTP to Jaeger in the monitoring stack. Return the
trace ID with the comparison, including the 502 path.

## Cost and verification

Only the comparison path and Go time handler have explicit spans.
The local collector keeps temporary data. The site uses three small,
sanitized [recordings](../evidence/traces.json) for deterministic replay.
The live test looks up the returned ID and asserts both parent links.
The [outage drill](../incidents/dependency-outage.md) checks partial failure.
