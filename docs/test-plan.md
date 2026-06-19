# Test Plan

Run these tests from inside the local VM.

## Milestone 1: Base VM and Repo

Commands:

```bash
cat /etc/os-release
hostnamectl
git status --short
find . -maxdepth 2 -type f | sort
```

Expected:

- Supported Linux distribution is shown.
- Repository files are present.
- Git is initialized and clean after committed milestones.

Evidence:

```bash
./scripts/capture-evidence.sh milestone-1-setup
```

## Milestone 2: Service and systemd

Commands:

```bash
sudo ./scripts/provision.sh
systemctl status infra-demo --no-pager
systemctl is-enabled infra-demo
curl -i http://127.0.0.1:8080/health
journalctl -u infra-demo --no-pager -n 30
```

Expected:

- Provisioning completes without errors.
- Service is enabled and active.
- Health endpoint returns HTTP 200 and JSON with `status: ok`.
- Journal contains startup and request logs.

Evidence:

```bash
./scripts/capture-evidence.sh milestone-2-service
```

## Milestone 3: Hardening and Automation

Commands:

```bash
sudo ./scripts/provision.sh
sudo ./scripts/provision.sh
sudo ./scripts/validate.sh
systemctl status infra-maintenance.timer --no-pager
sudo sshd -T | grep -E 'permitrootlogin|passwordauthentication|maxauthtries|x11forwarding|allowtcpforwarding'
sudo ufw status verbose || sudo firewall-cmd --list-all
stat -c "%U %G %a %n" /etc/infra-demo/infra-demo.env /var/log/infra-demo /var/lib/infra-demo
```

Expected:

- Second provisioning run is safe.
- Maintenance timer is enabled and active.
- SSH safe defaults are present.
- Firewall is active.
- Managed files have restricted permissions.

Evidence:

```bash
./scripts/capture-evidence.sh milestone-3-hardening
```

## Milestone 4: Validation and Reboot

Commands before reboot:

```bash
sudo ./scripts/validate.sh
uptime
```

Reboot:

```bash
sudo reboot
```

Commands after reboot:

```bash
cd linux_project
uptime
systemctl is-active infra-demo
curl -i http://127.0.0.1:8080/health
sudo ./scripts/validate.sh
```

Expected:

- Validation passes before reboot.
- Service starts automatically after reboot.
- Validation passes after reboot.

Evidence:

```bash
./scripts/capture-evidence.sh final-reboot-validation
```

## Milestone 5: Cleanup and Submission

Commands:

```bash
git log --oneline --decorate
git status --short
find evidence -maxdepth 3 -type f | sort
```

Expected:

- Meaningful commits exist.
- Working tree is clean except intentionally uncommitted evidence files.
- Evidence is organized by milestone.

