# What does a minimal runtime cost?

The first container experiments compared conventional and distroless
[Python](https://github.com/Ali12hamdan/devops-delivery-platform/blob/dcecfee6d82f6a64594d7b4e73f8758e1992533c/app_python/DOCKER.md)
and [Go](https://github.com/Ali12hamdan/devops-delivery-platform/blob/dcecfee6d82f6a64594d7b4e73f8758e1992533c/app_go/DOCKER.md)
images. The historical Go table labels one image as React and the screenshot
uses different repository names. A fresh comparison removes that ambiguity.

## One executable, two filesystems

Run `make images` using the local Docker builder on Linux. The
[experiment](../experiments/images/Dockerfile) copies the executable and web
assets from the scratch image into a pinned distroless static image.
[The check](../scripts/images.sh) compares the binaries byte for byte,
checks UID and GID 10001, and probes each server on its own loopback
interface with the root filesystem mounted read-only and capabilities dropped.

| Runtime | Exported filesystem in one linux/amd64 run | HTTP health |
| --- | ---: | --- |
| scratch | 14,828,544 bytes | Passed |
| Distroless static | 17,944,064 bytes | Passed |

The difference was 3,115,520 bytes for this build. Docker export measures a
flattened tar including metadata and padding. Registry transfers use compressed
layers. This experiment measures neither startup time nor vulnerability count.

Go embeds timezone data and provides its own health command. The smaller
scratch runtime works for this deployment. Python keeps its interpreter,
native dependencies and timezone database in a slim image. Both release
builds run as an unprivileged user.

## Pipeline evolution

The [original Python workflow](https://github.com/Ali12hamdan/devops-delivery-platform/blob/18fc13512dbbd1b5846cee4a0eff8b693c2f3b30/.github/workflows/py-ci.yml)
cached pip packages, ran tests and Snyk with a high severity threshold,
and included Docker Hub login, build and push steps. These are configuration
records. They do not establish the outcome of an individual hosted run.

The [verification workflow](../.github/workflows/verify.yml) runs both
services and their shared infrastructure through the same checks. Trivy
generates CycloneDX inventories and checks for fixable high and critical
issues. Checkov evaluates Terraform. The separate [release workflow](releases.md)
requires a green run for the tagged revision before publishing to GHCR.
