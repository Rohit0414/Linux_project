# Hardening Checklist

This checklist explains what the provisioning script applies, why it applies it,
how to verify it, and what was intentionally skipped for safety.

## Applied Settings

| Area | Setting | Why | Verification |
| --- | --- | --- | --- |
| Runtime user | `infra-demo` system user with `nologin` shell | The service does not need an interactive account. | `id infra-demo` and `getent passwd infra-demo` |
| Operator user | `infraops` non-root user in `sudo` or `wheel` | Operational work should not require direct root login. | `id infraops` |
| SSH root login | `PermitRootLogin no` | Blocks direct remote root access. | `sudo sshd -T | grep permitrootlogin` |
| SSH auth retries | `MaxAuthTries 3` | Reduces brute-force retry window. | `sudo sshd -T | grep maxauthtries` |
| SSH idle clients | `ClientAliveInterval 300`, `ClientAliveCountMax 2` | Cleans up abandoned sessions. | `sudo sshd -T | grep clientalive` |
| SSH forwarding | `X11Forwarding no`, `AllowTcpForwarding no` | Removes unneeded forwarding paths in this lab. | `sudo sshd -T | grep forwarding` |
| Firewall | Default deny incoming, allow outgoing, allow SSH | Exposes only required management access. | `sudo ufw status verbose` or `sudo firewall-cmd --list-all` |
| Demo bind | `127.0.0.1:8080` | Keeps the health service local unless explicitly exposed. | `ss -ltn` |
| Config ownership | `/etc/infra-demo/infra-demo.env` as `root:infra-demo` `0640` | Prevents casual edits and world-readable config. | `stat -c "%U %G %a %n" /etc/infra-demo/infra-demo.env` |
| App ownership | `/opt/infra-demo` owned by root | Service user can execute but not modify app code. | `stat -c "%U %G %a %n" /opt/infra-demo/app/infra_demo_server.py` |
| Logs/state ownership | `/var/log/infra-demo` and `/var/lib/infra-demo` as `infra-demo:infra-demo` `0750` | Service can write only to controlled locations. | `stat -c "%U %G %a %n" /var/log/infra-demo /var/lib/infra-demo` |
| systemd sandboxing | `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem=strict`, `ProtectHome`, empty `CapabilityBoundingSet` | Limits what the service can see or modify. | `systemctl cat infra-demo` |
| Unused services | Disable `avahi-daemon` and `cups` if present | These are usually unnecessary on a minimal server VM. | `systemctl is-enabled avahi-daemon cups` |
| Maintenance | Hourly systemd timer writes health snapshot and rotates oversized logs | Shows basic operations automation. | `systemctl status infra-maintenance.timer` |

## Configurable Settings

| Setting | Default | Reason |
| --- | --- | --- |
| `PasswordAuthentication` | `yes` | Left enabled by default to avoid locking out a local VM before SSH keys are installed. Set `INFRA_DISABLE_PASSWORD_SSH=1` once key access is verified. |
| Full package upgrade | Off | Package metadata is refreshed and required packages are installed. Full upgrades can be enabled with `INFRA_APPLY_UPGRADES=1` because they can take time and change reboot requirements. |
| Exposing port `8080` | Off | The service binds to localhost. Set `INFRA_EXPOSE_DEMO_PORT=1` only if testing from the host browser is required. |
| Passwordless sudo | Off | The operator user is added to the admin group. Lab-only NOPASSWD can be enabled with `INFRA_OPERATOR_PASSWORDLESS_SUDO=1`. |

## Intentionally Not Applied

| Skipped Item | Reason |
| --- | --- |
| Disk encryption changes | Not safe or necessary for an assignment VM baseline. |
| Partitioning or filesystem changes | Outside assignment scope and risky on user systems. |
| SELinux/AppArmor policy editing | The systemd sandbox gives useful service confinement without distribution-specific policy complexity. |
| Automatic firewall reset | The script configures required rules without wiping unrelated local VM rules. |
| fail2ban | Useful in exposed environments, but this lab keeps the demo service local and SSH hardening is enough for the assignment scope. |
| Cloud-init or cloud image customization | Cloud use is explicitly disallowed by the assignment. |

## Rollback Notes

Run this inside the local VM:

```bash
sudo ./scripts/uninstall.sh
```

By default it removes managed units, app files, config, and SSH drop-in while
keeping logs, state, and users. Add `INFRA_REMOVE_DATA=1` or
`INFRA_REMOVE_USERS=1` only when the VM is disposable.

