# Troubleshooting

## Provisioning Refuses to Run

Symptom:

```text
This assignment must run inside a local VM.
```

Fix:

- Confirm you are in VirtualBox, VMware, Hyper-V, UTM, KVM, or another local VM.
- If you are on a disposable lab machine and understand the risk:

  ```bash
  sudo INFRA_ALLOW_NON_VM=1 ./scripts/provision.sh
  ```

Do not use this override on your personal host.

## Service Is Not Active

Check:

```bash
systemctl status infra-demo --no-pager
journalctl -u infra-demo --no-pager -n 80
sudo systemd-analyze verify /etc/systemd/system/infra-demo.service
```

Common causes:

- Python 3 is missing.
- `/etc/infra-demo/infra-demo.env` has an invalid port.
- Port `8080` is already in use.

Fix:

```bash
sudo ss -tulpn | grep 8080
sudo systemctl restart infra-demo
```

## Health Endpoint Fails

Check:

```bash
curl -i http://127.0.0.1:8080/health
ss -ltn | grep 8080
```

If the service is bound to localhost, use `127.0.0.1` from inside the VM. To
test from the host browser, set `INFRA_DEMO_BIND=0.0.0.0` in the environment
file and reprovision with `INFRA_EXPOSE_DEMO_PORT=1`.

## SSH Login Changed

The script installs `/etc/ssh/sshd_config.d/99-infra-baseline.conf`.

Rollback from the VM console:

```bash
sudo rm -f /etc/ssh/sshd_config.d/99-infra-baseline.conf
sudo sshd -t
sudo systemctl restart ssh || sudo systemctl restart sshd
```

By default, password login is not disabled. Set
`INFRA_DISABLE_PASSWORD_SSH=1` only after key-based login is verified.

## Firewall Commands Differ by OS

Debian and Ubuntu use UFW:

```bash
sudo ufw status verbose
```

Rocky Linux uses firewalld:

```bash
sudo firewall-cmd --list-all
```

The validation script supports both.

## Maintenance Snapshot Is Missing

The timer runs five minutes after boot and hourly after that. Provisioning also
tries to run it once immediately. To trigger it manually:

```bash
sudo systemctl start infra-maintenance.service
cat /var/lib/infra-demo/health-snapshot.json
```

## Clean Rollback

Inside the disposable VM:

```bash
sudo ./scripts/uninstall.sh
```

To remove logs/state too:

```bash
sudo INFRA_REMOVE_DATA=1 ./scripts/uninstall.sh
```

