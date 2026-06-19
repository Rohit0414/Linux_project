#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

CONFIG_FILE="${INFRA_DEMO_CONFIG:-/etc/infra-demo/infra-demo.env}"
if [[ -r "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  . "$CONFIG_FILE"
fi

SERVICE_NAME="infra-demo"
STATE_DIR="${INFRA_DEMO_STATE_DIR:-/var/lib/infra-demo}"
LOG_PATH="${INFRA_DEMO_LOG_PATH:-/var/log/infra-demo/infra-demo.log}"
MAINTENANCE_LOG="${INFRA_DEMO_MAINTENANCE_LOG:-/var/log/infra-demo/maintenance.log}"
MAX_LOG_BYTES="${INFRA_DEMO_MAX_LOG_BYTES:-5242880}"

mkdir -p "$STATE_DIR" "$(dirname "$MAINTENANCE_LOG")"

timestamp="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
service_state="$(systemctl is-active "${SERVICE_NAME}.service" 2>/dev/null || true)"
boot_id="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || printf 'unknown')"
uptime_seconds="$(cut -d' ' -f1 /proc/uptime 2>/dev/null || printf '0')"
snapshot="${STATE_DIR}/health-snapshot.json"
tmp_snapshot="${snapshot}.$$"

cat >"$tmp_snapshot" <<JSON
{
  "generated_at": "${timestamp}",
  "service": "${SERVICE_NAME}",
  "service_state": "${service_state}",
  "boot_id": "${boot_id}",
  "uptime_seconds": "${uptime_seconds}"
}
JSON
mv "$tmp_snapshot" "$snapshot"
chmod 0640 "$snapshot"

if [[ -f "$LOG_PATH" ]]; then
  size_bytes="$(wc -c <"$LOG_PATH" | tr -d ' ')"
  if [[ "$size_bytes" =~ ^[0-9]+$ ]] && (( size_bytes > MAX_LOG_BYTES )); then
    rotated="${LOG_PATH}.$(date -u +%Y%m%dT%H%M%SZ).old"
    cp "$LOG_PATH" "$rotated"
    : >"$LOG_PATH"
    chmod 0640 "$rotated" "$LOG_PATH"
    printf '%s rotated %s to %s\n' "$timestamp" "$LOG_PATH" "$rotated" >>"$MAINTENANCE_LOG"
  fi
fi

find "$STATE_DIR" "$(dirname "$LOG_PATH")" -name '*.old' -type f -mtime +7 -print -delete >>"$MAINTENANCE_LOG" 2>&1 || true
printf '%s wrote health snapshot to %s\n' "$timestamp" "$snapshot" >>"$MAINTENANCE_LOG"

