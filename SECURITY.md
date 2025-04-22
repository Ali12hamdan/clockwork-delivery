# Security checks

Please keep credentials, access tokens, state files, environment dumps and
private host details out of issues and pull requests. For a sensitive finding,
use [private reporting](https://github.com/Ali12hamdan/clockwork-delivery/security/advisories/new).

## Scope of verification

- `make policy` checks the Terraform roots with Checkov. CI uses the checked-in
  provider locks and tests AWS and GitHub with mock providers.
- `docker compose build` followed by `make scan` checks the repository for
  secrets and runs Trivy against both local images. Fixable high or critical
  vulnerability findings block the build. Lower severity and unfixed findings
  are outside this gate. CycloneDX files are written to `build/security/`.
- [Dependabot](.github/dependabot.yml) proposes changes to GitHub Actions,
  Docker, Go, Python and Terraform dependencies. Updates still need review.
- Release jobs can write packages and releases. Verification jobs have read
  access to repository contents. The Pages deployment has its own permissions.

## Runtime scope

The local applications run without root privileges. The monitoring stack
enables anonymous viewing on loopback. Keep the demo on a trusted machine.
The [host deployment](docs/infrastructure.md) and [GitOps profiles](docs/kubernetes.md)
require an operator to review the target environment.
