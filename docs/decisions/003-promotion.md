# 003 · Separate publishing from promotion

**Accepted** · [Release workflow](../../.github/workflows/release.yml) · [ApplicationSet](../../deploy/argocd.yaml)

## Problem

A tag alone cannot prove which code passed CI. Rebuilding during deployment
can change dependencies. An unattended sync also risks replacing a working
release before someone reviews the deployment diff.

## Decision

Require a passing main-branch verification for the exact tagged commit.
Recheck the release builds and publish their digest references beside
checksums and CycloneDX inventories. Use separate environment values files.
Review the image change in Git, then sync the selected Argo CD application
manually.

## Cost and verification

Promotion is an explicit operation. A history rollback restores the running
workload, but the desired configuration must also be restored. The disposable
[GitOps check](../../scripts/gitops.sh) tests that sequence with a replica
override and verifies the visit count after rollback. It exercises the chart
and the controller independently of remote registry access.
