# Ansible Stretch Goal

The primary assignment deliverable is the Bash provisioning flow in
`scripts/provision.sh`. This directory provides an Ansible equivalent for
reviewers who want to see the same baseline expressed declaratively.

Run only inside a local VM:

```bash
ansible-playbook -i ansible/inventory.example.ini ansible/playbook.yml --ask-become-pass
```

The playbook intentionally mirrors the Bash flow:

- Required packages.
- Service and operator users.
- Managed directories and permissions.
- App, environment file, and systemd units.
- SSH safe defaults.
- UFW or firewalld baseline.
- Enabled service and maintenance timer.

It does not replace the Bash script required by the assignment.

