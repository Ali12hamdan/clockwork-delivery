# Release verification

The [release workflow](../.github/workflows/release.yml) accepts semantic
version tags. It checks for a successful push verification on `main` at the
tagged commit. It then builds the two Linux amd64 images, runs the HTTP smoke
tests and scans those builds. A failed gate stops publication.

## Use the published images

On a Linux amd64 Docker host, `make release-up smoke` pulls the image digests
in [compose.release.yaml](../compose.release.yaml). Use `make down` after
testing. To build current sources instead, use `make up smoke`.

The [v1.0.0 release](https://github.com/Ali12hamdan/clockwork-delivery/releases/tag/v1.0.0)
includes both image archives, a CycloneDX dependency inventory per service,
a Helm values file and checksums. Download and verify them from an empty
directory with the GitHub CLI and GNU coreutils.

```sh
gh release download v1.0.0 -R Ali12hamdan/clockwork-delivery
sha256sum --check SHA256SUMS
docker load -i clockwork-go.tar.gz
docker load -i clockwork-python.tar.gz
```

Checksums detect an unexpected file change relative to the downloaded manifest.
Inspect the image revision label against the Git tag if you need to trace a
build back to the source. The archives use GHCR version tags.

## Cut and promote a version

1. Update [the changelog](../CHANGELOG.md). Merge the reviewed commit to
   `main` and wait for all verification jobs to pass.
2. Create and push a new annotated `vMAJOR.MINOR.PATCH` tag at that commit.
   The workflow publishes both packages and attaches the inventories, portable
   images, `values-release.yaml` and `SHA256SUMS` to the GitHub release.
3. Download the assets and verify the checksums. Use the new digest references
   for the Compose release override and dev profile. Keep the chart's local
   tags for source builds. Promote the same references to the production
   profile after review. See the [rollback guide](kubernetes.md#gitops-and-rollback).
