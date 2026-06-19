# Evidence Folder

Keep generated proof from the local VM here. Do not commit secrets, private keys,
tokens, or screenshots that expose sensitive addresses.

Suggested structure:

```text
evidence/
├── logs/
│   ├── milestone-1-setup/
│   ├── milestone-2-service/
│   ├── milestone-3-hardening/
│   └── final-reboot-validation/
├── screenshots/
└── videos/
```

From inside the local VM, run:

```bash
./scripts/capture-evidence.sh milestone-2-service
```

Take screenshots manually for the milestones requested in the assignment PDF.

