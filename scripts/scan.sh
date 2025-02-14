#!/usr/bin/env bash
# Report the complete dependency inventory and block fixable high/critical findings.
set -euo pipefail
mkdir -p build/security
trivy fs --scanners secret --exit-code 1 --skip-dirs .venv --skip-dirs .git \
  --skip-dirs .terraform --skip-dirs build .
for service in go python; do
  image="clockwork-$service:local"
  trivy image --format cyclonedx --output "build/security/$service.cdx.json" "$image"
  trivy image --scanners vuln --ignore-unfixed --severity HIGH,CRITICAL \
    --no-progress --exit-code 1 "$image"
done
