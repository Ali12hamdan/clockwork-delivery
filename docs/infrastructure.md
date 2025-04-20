# Infrastructure checks

Each Terraform root can run independently. The Ansible deployment targets a
dedicated host. A local checkout needs no cloud credentials for the checks
below.

```sh
make terraform
make ansible
```

Use Terraform 1.13.5 and Ansible Core 2.21 with Python 3.12 to match CI.
Terraform downloads the providers selected by the committed lockfiles. The
tests use `mock_provider` and `command = plan`. The Ansible target parses the
playbook and checks a rendered Jinja2 configuration with Docker Compose on
localhost. It makes no SSH connection.

## Inspect the three plans

| Root | Inputs and behavior | Test coverage |
| --- | --- | --- |
| [Docker](../infra/terraform/docker/main.tf) | Builds the Go image from this checkout and binds the container to port 8081 on loopback | Binding and invalid port rejection |
| [AWS](../infra/terraform/aws/main.tf) | Takes a region, AMI, subnet, security group and instance profile. Returns the instance's private IP | No public IP, encrypted root volume and required IMDSv2 tokens |
| [GitHub](../infra/terraform/github/main.tf) | Reads [teams](../infra/terraform/github/teams.csv) and [repository access](../infra/terraform/github/access.csv) from CSV. Takes a sandbox organization and optional existing members | Team permissions, membership defaults and protected branches |

The AWS example needs an approved Ubuntu 24.04 x86 image for the selected
region and a network path from the controller. The GitHub example needs an
organization that supports branch protection for private repositories.
Credentials belong in provider-standard environment variables or local
credential stores. EC2 detailed monitoring is enabled. Real deployments can incur charges or change team access.
Review a plan and establish a protected state backend first. Keep state, plans
and local variable files outside version control.

## Configure an Ubuntu host

[The playbook](../infra/ansible/site.yml) uses two roles. The first installs
Docker and Compose from the Ubuntu repositories. The second copies an explicit
list of build inputs to `/opt/moscow-clock`, reconciles both containers and
checks the HTTP probes. It uses the same [Compose file](../compose.yaml) as
the local setup.

1. Choose a dedicated Ubuntu 24.04 host with SSH and sudo access.
2. Copy `infra/ansible/inventory/example.ini` to the ignored file
   `infra/ansible/inventory/inventory.local.ini`. Replace the sample hostname
   and SSH user.
3. Review the resolved targets before deploying.

```sh
inventory=infra/ansible/inventory/inventory.local.ini
ansible-playbook -i "$inventory" infra/ansible/site.yml --list-hosts
```

For an approved deployment, run the same command without `--list-hosts`.
Both ports remain on the host's loopback interface. To preview remotely, use
an SSH tunnel such as `ssh -N -L 5000:127.0.0.1:5000 ubuntu@your-host`.

For AWS discovery, [the optional EC2 inventory](../infra/ansible/inventory/clock.aws_ec2.yml)
requires the `amazon.aws` collection, boto3 and read access to EC2 inventory.
It selects running instances tagged `Project=moscow-clock` in `us-east-1`.
Match the region to your plan and verify the host list before using it.

## Docker lifecycle

The infrastructure job also performs a real apply and destroy on a disposable
runner using only the Docker root. A local validation created the image and
container, fetched `/api/time` on loopback and destroyed both resources. The
Go response identified `Europe/Moscow`. The image is cached separately under
`clockwork-go:terraform`. AWS and GitHub plans remain mocked.

If a local Docker builder cannot reach the Go module proxy through its default
network, `TF_VAR_build_network=host` is an optional Linux build setting for a
trusted build context. It has no effect on the running container's port binding.

## Rollout controls

The [application role](../infra/ansible/roles/clock) declares Docker as a
dependency. The full play installs the engine, copies the build inputs,
renders the two host ports and checks both HTTP probes. Set
`clock_python_port` and `clock_go_port` in inventory to override 5000 and
8080. Both must be distinct unprivileged ports. The application and
monitoring configuration still use the same internal ports.

| Tag | Scope |
| --- | --- |
| `engine` | Install Docker and Compose, then enable the daemon |
| `rollout` | Deploy to an already prepared host and verify both services |
| `retire` | Explicit opt-in only. Stop this Compose project and preserve its named volume |

Preview a selection with `ansible-playbook -i "$inventory" infra/ansible/site.yml --tags rollout --list-tasks`.
The [local preview](../infra/ansible/preview.yml) checks the loopback bindings
at 15000 and 18080. It exercises templating without claiming a remote deployment.

## Earlier deployments

The [Terraform report](https://github.com/Ali12hamdan/devops-delivery-platform/blob/39c351a7f53449ffb822cd0375ca34d8d4484774/terraform/TF.md)
records an AWS apply with one resource added, a GitHub repository import and
team management. An [Ansible deployment](https://github.com/Ali12hamdan/devops-delivery-platform/blob/9357b58109fab87333ee5bb595c3eb1a50cc3f8a/ansible/ANSIBLE.md)
reported the following totals. Hostnames, account details and state have
been omitted.

| Recorded play | OK | Changed | Unreachable | Failed |
| --- | ---: | ---: | ---: | ---: |
| Docker setup | 21 | 0 | 0 | 0 |
| Python rollout | 29 | 8 | 0 | 0 |

The original host role also configured Docker users and daemon settings.
The current play uses privilege escalation for deployment and leaves user
group membership under the operator's control.

## Compare a Yandex Cloud host plan

I found no verifiable Yandex deployment in the original records. The
[companion example](../experiments/yandex/main.tf) is a new plan exercise.
It asks how the private-interface requirement would translate from AWS to
a different provider.

Run `make yandex` with Terraform 1.13.5. The provider schema is real and the
[test provider](../experiments/yandex/host.tftest.hcl) is mocked. One case
checks the subnet, security group, NAT and IPv6 settings. The second confirms
that an empty group ID fails input validation. Both passed locally. The tests
make no cloud changes. They cannot establish account permissions, regional
availability or network reachability.
