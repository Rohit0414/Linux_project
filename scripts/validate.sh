#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVICE_NAME="infra-demo"
SERVICE_USER="${INFRA_SERVICE_USER:-infra-demo}"
OPERATOR_USER="${INFRA_OPERATOR_USER:-infraops}"
CONFIG_FILE="${INFRA_DEMO_CONFIG:-/etc/infra-demo/infra-demo.env}"

if [[ -r "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  . "$CONFIG_FILE"
elif [[ -r "$PROJECT_ROOT/config/infra-demo.env" ]]; then
  # shellcheck source=/dev/null
  . "$PROJECT_ROOT/config/infra-demo.env"
fi

DEMO_PORT="${INFRA_DEMO_PORT:-8080}"
DEMO_BIND="${INFRA_DEMO_BIND:-127.0.0.1}"
STATE_DIR="${INFRA_DEMO_STATE_DIR:-/var/lib/infra-demo}"

FAILURES=0
WARNINGS=0

pass() {
  printf '[PASS] %s\n' "$*"
}

fail() {
  printf '[FAIL] %s\n' "$*"
  FAILURES=$((FAILURES + 1))
}

warn() {
  printf '[WARN] %s\n' "$*"
  WARNINGS=$((WARNINGS + 1))
}

priv() {
  if (( EUID == 0 )); then
    "$@"
  elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    sudo "$@"
  else
    "$@"
  fi
}

capture_priv() {
  if (( EUID == 0 )); then
    "$@"
  elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    sudo "$@"
  else
    "$@"
  fi
}

check_command() {
  local cmd="$1"
  if command -v "$cmd" >/dev/null 2>&1; then
    pass "command available: $cmd"
  else
    fail "missing command: $cmd"
  fi
}

check_provisioning_preflight() {
  local missing=0

  [[ -f /etc/systemd/system/infra-demo.service ]] || missing=1
  [[ -f /etc/infra-demo/infra-demo.env ]] || missing=1
  [[ -d /opt/infra-demo ]] || missing=1

  if (( missing == 1 )); then
    printf '[INFO] Provisioned install not detected yet. Run: sudo ./scripts/provision.sh\n'
    printf '[INFO] Then rerun validation: sudo ./scripts/validate.sh\n\n'
  fi
}

check_systemd() {
  if systemctl is-enabled --quiet "${SERVICE_NAME}.service"; then
    pass "${SERVICE_NAME}.service is enabled"
  else
    fail "${SERVICE_NAME}.service is not enabled"
  fi

  if systemctl is-active --quiet "${SERVICE_NAME}.service"; then
    pass "${SERVICE_NAME}.service is active"
  else
    fail "${SERVICE_NAME}.service is not active"
  fi

  if systemctl is-enabled --quiet infra-maintenance.timer; then
    pass "infra-maintenance.timer is enabled"
  else
    fail "infra-maintenance.timer is not enabled"
  fi

  if systemctl is-active --quiet infra-maintenance.timer; then
    pass "infra-maintenance.timer is active"
  else
    fail "infra-maintenance.timer is not active"
  fi
}

check_health() {
  local tmp
  tmp="$(mktemp)"
  if curl -fsS --max-time 5 "http://127.0.0.1:${DEMO_PORT}/health" -o "$tmp"; then
    if grep -q '"status": "ok"' "$tmp"; then
      pass "HTTP health endpoint returned status ok"
    else
      fail "HTTP health endpoint did not contain expected status"
      cat "$tmp"
    fi
  else
    fail "HTTP health endpoint failed on http://127.0.0.1:${DEMO_PORT}/health"
  fi
  rm -f "$tmp"
}

check_ports() {
  if ! command -v ss >/dev/null 2>&1; then
    fail "ss command is missing; cannot inspect listening ports"
    return
  fi

  local listeners
  listeners="$(ss -H -ltn || true)"

  if printf '%s\n' "$listeners" | awk '{print $4}' | grep -Eq "(:|\\])${DEMO_PORT}$"; then
    pass "service port ${DEMO_PORT} is listening"
  else
    fail "service port ${DEMO_PORT} is not listening"
  fi

  if [[ "$DEMO_BIND" == "127.0.0.1" ]]; then
    if printf '%s\n' "$listeners" | awk '{print $4}' | grep -Eq "(127\\.0\\.0\\.1|localhost):${DEMO_PORT}$"; then
      pass "demo service is bound to localhost"
    else
      fail "demo service should be bound to localhost but was not found on ${DEMO_BIND}:${DEMO_PORT}"
    fi
  fi
}

check_firewall() {
  if command -v ufw >/dev/null 2>&1; then
    local status
    status="$(capture_priv ufw status 2>/dev/null || true)"
    if printf '%s\n' "$status" | grep -qi 'Status: active'; then
      pass "UFW firewall is active"
    else
      fail "UFW firewall is not active"
    fi

    if printf '%s\n' "$status" | grep -Eq '22/tcp|OpenSSH'; then
      pass "firewall allows SSH"
    else
      fail "firewall SSH allow rule not found"
    fi
    return
  fi

  if command -v firewall-cmd >/dev/null 2>&1; then
    if capture_priv firewall-cmd --state 2>/dev/null | grep -qx running; then
      pass "firewalld is running"
    else
      fail "firewalld is not running"
    fi

    if capture_priv firewall-cmd --list-services 2>/dev/null | grep -qw ssh; then
      pass "firewalld allows SSH"
    else
      fail "firewalld SSH service rule not found"
    fi
    return
  fi

  fail "no supported firewall tool found"
}

check_users() {
  if id "$SERVICE_USER" >/dev/null 2>&1; then
    pass "service user exists: $SERVICE_USER"
  else
    fail "service user missing: $SERVICE_USER"
  fi

  if id "$OPERATOR_USER" >/dev/null 2>&1; then
    pass "operator user exists: $OPERATOR_USER"
  else
    fail "operator user missing: $OPERATOR_USER"
  fi
}

stat_field() {
  local format="$1"
  local path="$2"
  stat -c "$format" "$path" 2>/dev/null || printf 'missing'
}

check_exact_stat() {
  local path="$1"
  local expected_owner="$2"
  local expected_mode="$3"
  local owner mode

  owner="$(stat_field '%U:%G' "$path")"
  mode="$(stat_field '%a' "$path")"

  if [[ "$owner" == "$expected_owner" && "$mode" == "$expected_mode" ]]; then
    pass "$path has owner $owner and mode $mode"
  else
    fail "$path expected ${expected_owner} ${expected_mode}, got ${owner} ${mode}"
  fi
}

check_permissions() {
  check_exact_stat /etc/infra-demo/infra-demo.env "root:${SERVICE_USER}" "640"
  check_exact_stat /var/log/infra-demo "${SERVICE_USER}:${SERVICE_USER}" "750"
  check_exact_stat /var/lib/infra-demo "${SERVICE_USER}:${SERVICE_USER}" "750"
  check_exact_stat /opt/infra-demo/app/infra_demo_server.py "root:root" "755"
}

check_logs() {
  local journal
  journal="$(capture_priv journalctl -q -u "${SERVICE_NAME}.service" --since '30 minutes ago' --no-pager -n 20 -o cat 2>/dev/null || true)"
  if [[ -n "$journal" ]]; then
    pass "recent journal logs exist for ${SERVICE_NAME}.service"
  else
    fail "no recent journal logs found for ${SERVICE_NAME}.service"
  fi
}

check_maintenance_snapshot() {
  local snapshot="${STATE_DIR}/health-snapshot.json"
  if [[ -f "$snapshot" ]]; then
    if python3 -m json.tool "$snapshot" >/dev/null 2>&1; then
      pass "maintenance snapshot exists and is valid JSON"
    else
      fail "maintenance snapshot exists but is not valid JSON: $snapshot"
    fi
  else
    warn "maintenance snapshot not found yet: $snapshot"
  fi
}

check_reboot_context() {
  local boot_time
  boot_time="$(uptime -s 2>/dev/null || true)"
  if [[ -n "$boot_time" ]]; then
    pass "boot time available for reboot evidence: $boot_time"
  else
    warn "could not read boot time with uptime -s"
  fi
}

main() {
  printf 'Infra Demo validation\n'
  printf 'Service: %s\n' "$SERVICE_NAME"
  printf 'Health URL: http://127.0.0.1:%s/health\n\n' "$DEMO_PORT"

  check_provisioning_preflight
  check_command systemctl
  check_command curl
  check_command python3
  check_command ss
  check_systemd
  check_health
  check_ports
  check_firewall
  check_users
  check_permissions
  check_logs
  check_maintenance_snapshot
  check_reboot_context

  printf '\nValidation summary: %s failure(s), %s warning(s)\n' "$FAILURES" "$WARNINGS"
  if (( FAILURES > 0 )); then
    exit 1
  fi
}

main "$@"
