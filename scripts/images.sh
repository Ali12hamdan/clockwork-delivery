#!/usr/bin/env bash
# Measure flattened filesystems so the result does not depend on layer caching.
set -euo pipefail
tmp=$(mktemp -d)
container=
cleanup() {
  if [[ -n "$container" ]]; then docker rm -f "$container" >/dev/null; fi
  rm -r -- "$tmp"
}
trap cleanup EXIT
docker compose build go
docker build -t clockwork-go:distroless experiments/images
for variant in local distroless; do
  image="clockwork-go:$variant"
  test "$(docker inspect --type image -f '{{.Config.User}}' "$image")" = 10001:10001
  container=$(docker run --network none --read-only --cap-drop ALL -d "$image")
  docker exec "$container" /clock healthcheck
  docker cp "$container:/clock" "$tmp/$variant"
  bytes=$(docker export "$container" | wc -c)
  printf '%-12s %s bytes\n' "$variant" "$bytes"
  docker rm -f "$container" >/dev/null
  container=
done
cmp "$tmp/local" "$tmp/distroless"
echo "Identical Go binaries, both health checks passed"
