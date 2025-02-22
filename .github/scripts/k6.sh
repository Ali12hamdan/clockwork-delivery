#!/usr/bin/env bash
set -euo pipefail
dest="$RUNNER_TEMP/k6-bin"
mkdir -p "$dest"
cd "$dest"
curl -fsSL --retry 3 https://github.com/grafana/k6/releases/download/v2.4.0/k6-v2.4.0-linux-amd64.tar.gz -o k6.tgz
echo '5a5ecf23529ccf93135bc7e5b0c1cd5126ecf5f2672e22eed1556a0ab74abb87  k6.tgz' | sha256sum --check
tar -xzf k6.tgz --strip-components=1 k6-v2.4.0-linux-amd64/k6
echo "$dest" >> "$GITHUB_PATH"
