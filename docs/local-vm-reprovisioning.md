# Local VM Reprovisioning Guide

This project must be demonstrated in a local VM only. Do not use AWS, Azure,
Google Cloud, DigitalOcean, Oracle Cloud, Linode, or any other cloud provider.

## Recommended VM Setup

Use one of:

- VirtualBox
- VMware Workstation or Player
- Hyper-V
- UTM
- GNOME Boxes
- KVM/libvirt on a local workstation

Suggested VM resources:

- 2 vCPU
- 2 GB RAM minimum
- 20 GB disk
- NAT networking is enough for this assignment

Install one supported OS:

- Ubuntu Server 22.04 or 24.04 LTS
- Debian 12
- Rocky Linux 9

## Snapshot Flow

1. Install the OS from a local ISO.
2. Log in through the VM console.
3. Install Git if needed:

   ```bash
   sudo apt-get update && sudo apt-get install -y git
   ```

   On Rocky Linux:

   ```bash
   sudo dnf install -y git
   ```

4. Clone the repository:

   ```bash
   git clone <your-repository-url> linux_project
   cd linux_project
   ```

5. Take a local VM snapshot named `before-linux-project-provision`.
6. Run provisioning:

   ```bash
   sudo ./scripts/provision.sh
   ```

7. Validate:

   ```bash
   sudo ./scripts/validate.sh
   ```

8. Capture evidence:

   ```bash
   ./scripts/capture-evidence.sh milestone-3-hardening
   ```

9. Reboot and validate again:

   ```bash
   sudo reboot
   ```

   After reconnecting:

   ```bash
   cd linux_project
   sudo ./scripts/validate.sh
   ./scripts/capture-evidence.sh final-reboot-validation
   ```

10. Restore the snapshot and rerun provisioning to prove repeatability.

## Local Clone Flow

If your virtualization tool supports cloning, clone the VM after the base OS
install and before provisioning. Name the clone `linux-project-clean-rerun`.
Run the same commands in the clone to show that no cloud resource or external
server is required.

## Export Notes

For a stretch goal, export a local appliance after provisioning:

- VirtualBox: `File > Export Appliance`
- VMware: export or copy the VM folder
- UTM: duplicate or export the local VM bundle

Do not submit the appliance unless requested. The repository, screenshots, logs,
and demo video are enough for the assignment.

