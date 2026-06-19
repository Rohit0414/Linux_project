# Accidental Host Runbook

The assignment requires provisioning and evidence from a local VM only. If this
project was accidentally provisioned on a personal laptop or desktop host, do
not submit that host output as evidence.

## Safe Cleanup

From the project directory on the host:

```bash
sudo INFRA_ALLOW_NON_VM=1 ./scripts/uninstall.sh
```

By default this removes the managed app files, systemd units, config, and SSH
drop-in while keeping logs, state, and users.

To remove the project logs/state too:

```bash
sudo INFRA_ALLOW_NON_VM=1 INFRA_REMOVE_DATA=1 ./scripts/uninstall.sh
```

Only remove users if you are sure they were created only for this lab:

```bash
sudo INFRA_ALLOW_NON_VM=1 INFRA_REMOVE_USERS=1 ./scripts/uninstall.sh
```

## Manual Review After Cleanup

The cleanup script intentionally does not undo broad host-level choices that may
already be useful or may predate this lab. Review these manually:

```bash
hostnamectl
timedatectl
sudo ufw status verbose
systemctl is-enabled avahi-daemon cups 2>/dev/null || true
```

If the hostname was changed to `infra-demo-vm`, restore your preferred hostname:

```bash
sudo hostnamectl set-hostname jarvis
```

If UFW was enabled only by this lab and you do not want it on the host:

```bash
sudo ufw status verbose
sudo ufw disable
```

Do not disable the firewall if you depend on it for normal host security.

## Correct Next Step

Create a local VM using VirtualBox, VMware, Hyper-V, UTM, GNOME Boxes, or
KVM/libvirt. Clone this repository inside that VM, then run:

```bash
sudo ./scripts/provision.sh
sudo ./scripts/validate.sh
sudo reboot
cd linux_project
sudo ./scripts/validate.sh
```

Use only the VM output, screenshots, logs, and demo video for submission.

