# Does the workload receive the right value?

`make secrets` tests two ways to deliver the same random marker in a fresh
kind cluster. The [test](../scripts/secrets.sh) prints the result of each
comparison and discards its temporary files and cluster on exit.

Use Linux amd64 with Docker Compose, kind, kubectl, Helm, curl, OpenSSL,
SOPS and age-keygen. See the [CI installer](../.github/scripts/kube-tools.sh)
for tool versions. No existing Vault server, saved key or cluster login is
needed. The chart and server images are pinned by checksum.

## Encrypted manifest

1. Generate a temporary age key and random marker. Ask kubectl to render a
   Kubernetes Secret client-side and pipe its YAML directly into SOPS.
2. Encrypt the data field. Check for an encrypted payload, decrypt into
   kubectl, and read the value back through the Kubernetes API.
3. Decode the field, compare its bytes to the marker and delete the Secret.
   Base64 is a transport encoding. The SOPS step provides file encryption.

## Workload identity

The script installs Vault in development mode with a disposable root token.
A reader policy grants access to one KV v2 path. The Kubernetes auth role
binds that policy to the `sealed-python` service account in `default`.
The [Flask StatefulSet](../deploy/chart/templates/python.yaml) opts in to
injection. After admission, the test looks for the generated marker in
`/vault/secrets/demo` **inside the application container**.

| Local result | Evidence printed by the check |
| --- | --- |
| Encrypted manifest | SOPS round trip matched the generated marker |
| Injected file | Vault agent delivered the expected value to the Python container |

The clock never displays the injected data. The marker is synthetic and
short-lived. Development mode, the Helm release metadata containing its
temporary root token and the unencrypted local cluster are suitable only
for this disposable rehearsal. Production deployments need independent
key management, storage, transport security and auditing.

The [earlier implementation](https://github.com/Ali12hamdan/devops-delivery-platform/tree/9084e4b3a9086c0b6378009f874db0aa1590e006/k8s/helm)
included a Secret template, encrypted values and injector configuration.
This run uses newly generated data throughout.
