# Linux Infrastructure Mini Lab

This repository is a local-VM Linux provisioning project for the Linux
Infrastructure Intern take-home assignment. It turns a fresh Ubuntu, Debian, or
Rocky Linux VM into a small deployment-ready baseline with:

- Idempotent Bash provisioning.
- A Python HTTP health service managed by systemd.
- A systemd maintenance timer.
- Basic SSH, firewall, package, ownership, and service hardening.
- A validation script that proves the service, firewall, users, permissions,
  logs, and reboot behavior.
- Evidence helpers and documentation for local VM reprovisioning.

The project intentionally uses no cloud VM, cloud account, or cloud image.

## Safety Boundary

Run this inside a disposable local VM only. The provisioning script refuses to
run unless a VM is detected. For an exceptional lab override, set
`INFRA_ALLOW_NON_VM=1`, but do not use that on your personal host.

If you accidentally ran provisioning on your personal host, do not use that
output for submission. Follow [docs/accidental-host-runbook.md](docs/accidental-host-runbook.md)
to clean up and rerun the project inside a local VM.

The script never formats disks, deletes partitions, or writes outside the
expected Linux system paths:

- `/opt/infra-demo`
- `/etc/infra-demo`
- `/etc/systemd/system/infra-demo*`
- `/var/log/infra-demo`
- `/var/lib/infra-demo`
- `/etc/ssh/sshd_config.d/99-infra-baseline.conf`

## Supported Local VM OS

Test target:

- Ubuntu Server 22.04 LTS or 24.04 LTS
- Debian 12
- Rocky Linux 9

The scripts detect Debian-like and Red Hat-like distributions using
`/etc/os-release`.

## Quick Start

Inside a fresh local VM:

```bash
git clone <your-repository-url> linux_project
cd linux_project
sudo ./scripts/provision.sh
sudo ./scripts/validate.sh
curl -i http://127.0.0.1:8080/health
```

Then prove reboot survival:

```bash
sudo reboot
```

After the VM comes back:

```bash
cd linux_project
sudo ./scripts/validate.sh
./scripts/capture-evidence.sh final-reboot-validation
```

## What Provisioning Does

`scripts/provision.sh` performs the baseline setup:

- Detects the OS family.
- Updates package metadata and installs required tools.
- Optionally applies full package upgrades with `INFRA_APPLY_UPGRADES=1`.
- Sets hostname and timezone.
- Creates a service user named `infra-demo`.
- Creates a non-root operational user named `infraops`.
- Installs the app, environment file, systemd service, and timer.
- Applies SSH safe defaults.
- Enables a host firewall with SSH allowed.
- Binds the demo HTTP service to localhost on port `8080`.
- Enables service and timer startup on boot.

Running the script multiple times is expected to be safe. It updates managed
files in place, avoids duplicate users, and reuses existing directories.

## Runtime Architecture

```text
infra-demo.service
  /usr/bin/python3 /opt/infra-demo/app/infra_demo_server.py
  runs as infra-demo:infra-demo
  reads /etc/infra-demo/infra-demo.env
  logs to journalctl and /var/log/infra-demo/infra-demo.log

infra-maintenance.timer
  runs infra-maintenance.service hourly
  writes /var/lib/infra-demo/health-snapshot.json
  rotates oversized local service logs
```

Default health endpoint:

```bash
curl -i http://127.0.0.1:8080/health
```

Optional metrics endpoint:

```bash
curl -i http://127.0.0.1:8080/metrics
```

## Configuration

The source environment file is `config/infra-demo.env`. Provisioning installs it
to `/etc/infra-demo/infra-demo.env` with `root:infra-demo` ownership and mode
`0640`.

Useful provisioning overrides:

| Variable | Default | Purpose |
| --- | --- | --- |
| `INFRA_HOSTNAME` | `infra-demo-vm` | Hostname to set inside the VM. |
| `INFRA_TIMEZONE` | `UTC` | Timezone to configure. |
| `INFRA_OPERATOR_USER` | `infraops` | Non-root sudo-capable user. |
| `INFRA_APPLY_UPGRADES` | `0` | Set to `1` to run full package upgrades. |
| `INFRA_DISABLE_PASSWORD_SSH` | `0` | Set to `1` after SSH keys are installed. |
| `INFRA_EXPOSE_DEMO_PORT` | `0` | Set to `1` to allow port `8080` through the firewall. |
| `INFRA_OPERATOR_PASSWORDLESS_SUDO` | `0` | Set to `1` for a managed lab-only NOPASSWD sudo rule. |

Example:

```bash
sudo INFRA_HOSTNAME=local-infra-01 INFRA_APPLY_UPGRADES=1 ./scripts/provision.sh
```

## Validation

Run:

```bash
sudo ./scripts/validate.sh
```

The validation script checks:

- `infra-demo.service` is enabled and active.
- `infra-maintenance.timer` is enabled and active.
- The HTTP health endpoint returns `status: ok`.
- The service port is listening on the expected bind address.
- UFW or firewalld is active and SSH is allowed.
- `infra-demo` and `infraops` users exist.
- Managed files and directories have expected owners and modes.
- Recent `journalctl` logs exist.
- Maintenance snapshot JSON exists when the timer or immediate run has executed.
- Boot time is visible for reboot evidence.

## Evidence Workflow

After each milestone, capture terminal evidence:

```bash
./scripts/capture-evidence.sh milestone-1-setup
./scripts/capture-evidence.sh milestone-2-service
./scripts/capture-evidence.sh milestone-3-hardening
./scripts/capture-evidence.sh final-reboot-validation
```

Generated logs go under `evidence/logs/`, which is ignored by Git to avoid
accidentally committing host details. Screenshots and demo videos should be kept
under `evidence/screenshots/` and `evidence/videos/` locally, then curated for
submission.

## Local Reprovisioning

Recommended local-only flow:

1. Create a fresh VM from an Ubuntu, Debian, or Rocky ISO.
2. Install Git and clone this repository.
3. Take a VM snapshot named `before-linux-project-provision`.
4. Run `sudo ./scripts/provision.sh`.
5. Run `sudo ./scripts/validate.sh`.
6. Reboot and run validation again.
7. Restore the snapshot and rerun provisioning to demonstrate repeatability.

Detailed instructions are in [docs/local-vm-reprovisioning.md](docs/local-vm-reprovisioning.md).

## Demo Video Checklist

A 1-3 minute demo should show:

- The VM OS/version and proof it is local.
- `git log --oneline` with milestone commits.
- `sudo ./scripts/provision.sh` completing.
- `systemctl status infra-demo`.
- `curl -i http://127.0.0.1:8080/health`.
- `sudo ./scripts/validate.sh`.
- `sudo reboot`.
- Post-reboot validation passing.

Use [docs/demo-script.md](docs/demo-script.md) as a recording script.

Demo video link: add the final local-VM recording link here before submission.

## Stretch Goals Included

- Ansible equivalent in `ansible/playbook.yml`.
- Rollback helper in `scripts/uninstall.sh`.
- Evidence capture helper in `scripts/capture-evidence.sh`.
- `/metrics` endpoint for simple monitoring-style output.
- Local VM snapshot and restore documentation.

## Troubleshooting

See [docs/troubleshooting.md](docs/troubleshooting.md) for common issues such as
VM detection, SSH access, firewall differences, service startup failures, and
validation warnings.

## AI Assistance Notes

AI assistance was used to draft boilerplate structure, organize documentation,
and review Bash/systemd patterns. Every submitted command and configuration
should still be manually reviewed by the candidate before submission. The final
VM run, screenshots, demo video, and validation output must be generated and
verified manually in the local VM.
