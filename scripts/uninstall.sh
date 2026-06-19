#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

ALLOW_NON_VM="${INFRA_ALLOW_NON_VM:-0}"
REMOVE_DATA="${INFRA_REMOVE_DATA:-0}"
REMOVE_USERS="${INFRA_REMOVE_USERS:-0}"
OPERATOR_USER="${INFRA_OPERATOR_USER:-infraops}"
SERVICE_USER="${INFRA_SERVICE_USER:-infra-demo}"

die() {
  printf '[infra-uninstall] ERROR: %s\n' "$*" >&2
  exit 1
}

log() {
  printf '[infra-uninstall] %s\n' "$*"
}

require_root() {
  (( EUID == 0 )) || die "Run with sudo or as root"
}

require_local_vm() {
  if [[ "$ALLOW_NON_VM" == "1" ]]; then
    return
  fi

  if command -v systemd-detect-virt >/dev/null 2>&1 && systemd-detect-virt --quiet --vm; then
    return
  fi

  die "Refusing to uninstall outside detected VM. Set INFRA_ALLOW_NON_VM=1 only for a disposable lab machine."
}

main() {
  require_root
  require_local_vm

  log "Stopping systemd units"
  systemctl disable --now infra-maintenance.timer >/dev/null 2>&1 || true
  systemctl disable --now infra-demo.service >/dev/null 2>&1 || true

  log "Removing managed systemd unit files and SSH drop-in"
  rm -f /etc/systemd/system/infra-demo.service
  rm -f /etc/systemd/system/infra-maintenance.service
  rm -f /etc/systemd/system/infra-maintenance.timer
  rm -f /etc/ssh/sshd_config.d/99-infra-baseline.conf
  rm -f "/etc/sudoers.d/90-${OPERATOR_USER}-infra"
  systemctl daemon-reload

  log "Removing installed application and config"
  rm -rf /opt/infra-demo
  rm -rf /etc/infra-demo

  if [[ "$REMOVE_DATA" == "1" ]]; then
    log "Removing logs and state because INFRA_REMOVE_DATA=1"
    rm -rf /var/log/infra-demo /var/lib/infra-demo
  else
    log "Keeping /var/log/infra-demo and /var/lib/infra-demo; set INFRA_REMOVE_DATA=1 to remove"
  fi

  if [[ "$REMOVE_USERS" == "1" ]]; then
    log "Removing service/operator users because INFRA_REMOVE_USERS=1"
    userdel "$SERVICE_USER" >/dev/null 2>&1 || true
    userdel "$OPERATOR_USER" >/dev/null 2>&1 || true
  else
    log "Keeping users $SERVICE_USER and $OPERATOR_USER; set INFRA_REMOVE_USERS=1 to remove"
  fi

  systemctl try-restart ssh.service >/dev/null 2>&1 || systemctl try-restart sshd.service >/dev/null 2>&1 || true
  log "Uninstall complete"
}

main "$@"

