#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LABEL="${1:-manual-capture}"
SAFE_LABEL="$(printf '%s' "$LABEL" | tr -cs 'A-Za-z0-9._-' '-')"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_DIR="$PROJECT_ROOT/evidence/logs/${SAFE_LABEL}/${STAMP}"

mkdir -p "$OUT_DIR"

run_capture() {
  local name="$1"
  shift
  {
    printf '$'
    printf ' %q' "$@"
    printf '\n\n'
    "$@"
  } >"$OUT_DIR/${name}.txt" 2>&1 || true
}

run_shell_capture() {
  local name="$1"
  local command_text="$2"
  {
    printf '$ %s\n\n' "$command_text"
    bash -lc "$command_text"
  } >"$OUT_DIR/${name}.txt" 2>&1 || true
}

run_capture os-release cat /etc/os-release
run_capture hostname hostnamectl
run_capture timezone timedatectl
run_capture uptime uptime
run_capture repo-tree find "$PROJECT_ROOT" -maxdepth 3 -type f
run_capture infra-demo-status systemctl --no-pager --full status infra-demo.service
run_capture maintenance-timer systemctl --no-pager --full status infra-maintenance.timer
run_capture infra-demo-journal journalctl -u infra-demo.service --no-pager -n 80
run_capture maintenance-journal journalctl -u infra-maintenance.service --no-pager -n 80
run_capture health curl -i --max-time 5 http://127.0.0.1:8080/health
run_capture ports ss -tulpn
run_shell_capture firewall 'if command -v ufw >/dev/null 2>&1; then sudo ufw status verbose; elif command -v firewall-cmd >/dev/null 2>&1; then sudo firewall-cmd --list-all; else echo "no supported firewall found"; fi'
run_shell_capture users 'id infraops && id infra-demo'
run_shell_capture permissions 'stat -c "%U %G %a %n" /etc/infra-demo/infra-demo.env /var/log/infra-demo /var/lib/infra-demo /opt/infra-demo/app/infra_demo_server.py'
run_shell_capture validation "sudo '$PROJECT_ROOT/scripts/validate.sh'"

printf 'Evidence captured in %s\n' "$OUT_DIR"

