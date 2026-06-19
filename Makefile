SHELL := /usr/bin/env bash

.PHONY: help lint shellcheck pycheck unitcheck tree

help:
	@printf 'Targets:\n'
	@printf '  make lint       Run available static checks\n'
	@printf '  make shellcheck Run shellcheck when installed\n'
	@printf '  make pycheck    Compile-check the Python service\n'
	@printf '  make unitcheck  Verify systemd units after provisioning\n'
	@printf '  make tree       Print repository file tree\n'

lint: shellcheck pycheck unitcheck

shellcheck:
	@if command -v shellcheck >/dev/null 2>&1; then \
		shellcheck scripts/*.sh; \
	else \
		printf 'shellcheck not installed; skipping\n'; \
	fi

pycheck:
	python3 -m py_compile app/infra_demo_server.py

unitcheck:
	@if command -v systemd-analyze >/dev/null 2>&1 && [[ -d /opt/infra-demo ]]; then \
		systemd-analyze verify \
			/etc/systemd/system/infra-demo.service \
			/etc/systemd/system/infra-maintenance.service \
			/etc/systemd/system/infra-maintenance.timer; \
	else \
		printf 'systemd unit verification skipped; run after provisioning inside the VM\n'; \
	fi

tree:
	find . -maxdepth 3 -type f | sort

