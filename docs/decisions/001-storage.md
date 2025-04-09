# 001 · Give the visit counter a single owner

**Accepted** · [StatefulSet](../../deploy/chart/templates/python.yaml) · [Replacement test](../../scripts/cluster.sh)

## Problem

A Flask page view must increment a durable total exactly once per GET, even
when requests overlap. A text file can lose writes during concurrent
read-modify-write cycles. Per-replica databases would give each visitor a
different total depending on routing.

## Decision

Use one Flask pod with a persistent claim, SQLite transactions and one
threaded worker. Keep the Go clock independent. Give it a Deployment and
allow CPU-based scaling. Keep probes and telemetry off the counted path.

## Cost and verification

Flask trades horizontal scale for simple storage. A pod replacement can
briefly interrupt the endpoint. The claim protects against pod replacement
only. A node or volume loss needs a separate backup strategy.

The [threaded test](../../services/python/test_app.py) sends 40 requests and
checks the count. The cluster test checks persistence after a replacement.
Move to a shared transactional database before adding Flask replicas.
