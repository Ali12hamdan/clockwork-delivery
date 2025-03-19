#!/usr/bin/env bash
set -euo pipefail
version="${GITHUB_REF_NAME:?}"
registry="ghcr.io/${GITHUB_REPOSITORY,,}"
mkdir -p build/release
cp build/security/*.cdx.json build/release/
out=build/release/values-release.yaml
echo "$GH_TOKEN" | docker login ghcr.io -u "$GITHUB_ACTOR" --password-stdin
trap 'docker logout ghcr.io' EXIT
for service in go python; do
  image="$registry-$service"
  ref="$image:$version"
  docker tag "clockwork-$service:local" "$ref"
  docker push "$ref"
  digest=$(docker inspect "$ref" --format '{{range .RepoDigests}}{{println .}}{{end}}' |
    awk -v prefix="$image@sha256:" 'index($0,prefix)==1 {print $0; exit}')
  test -n "$digest"
  docker pull "$digest"
  printf '%s:\n  image: %s\n' "$service" "$digest" >> "$out"
  docker save "$ref" | gzip -1 > "build/release/clockwork-$service.tar.gz"
done
(cd build/release && sha256sum -- *.tar.gz *.json *.yaml > SHA256SUMS)
gh release create "$version" --verify-tag --title "Clockwork Delivery $version" \
  --notes-file CHANGELOG.md build/release/*
