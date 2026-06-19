# Demo Video Script

Target length: 1 to 3 minutes.

## Scene 1: Local VM Context

Show:

```bash
cat /etc/os-release
hostnamectl
systemd-detect-virt --vm
pwd
```

Say that the assignment is running inside a local VM, not a cloud VM.

## Scene 2: Repository and Commits

Show:

```bash
find . -maxdepth 2 -type f | sort
git log --oneline --decorate -n 8
```

Mention the main files:

- `scripts/provision.sh`
- `scripts/validate.sh`
- `systemd/infra-demo.service`
- `systemd/infra-maintenance.timer`
- `docs/hardening-checklist.md`

## Scene 3: Provisioning

Show:

```bash
sudo ./scripts/provision.sh
```

If already provisioned, say the second run demonstrates idempotency.

## Scene 4: Service Health

Show:

```bash
systemctl status infra-demo --no-pager
curl -i http://127.0.0.1:8080/health
journalctl -u infra-demo --no-pager -n 10
```

## Scene 5: Hardening and Timer

Show:

```bash
sudo ufw status verbose || sudo firewall-cmd --list-all
systemctl status infra-maintenance.timer --no-pager
stat -c "%U %G %a %n" /etc/infra-demo/infra-demo.env /var/log/infra-demo /var/lib/infra-demo
```

## Scene 6: Validation and Reboot

Show before reboot:

```bash
sudo ./scripts/validate.sh
sudo reboot
```

Resume recording after reboot:

```bash
cd linux_project
uptime
systemctl is-active infra-demo
sudo ./scripts/validate.sh
```

End by showing the final evidence capture:

```bash
./scripts/capture-evidence.sh final-reboot-validation
```

