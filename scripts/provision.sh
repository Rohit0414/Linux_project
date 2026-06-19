#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SERVICE_NAME="infra-demo"
SERVICE_USER="${INFRA_SERVICE_USER:-infra-demo}"
OPERATOR_USER="${INFRA_OPERATOR_USER:-infraops}"
TARGET_HOSTNAME="${INFRA_HOSTNAME:-infra-demo-vm}"
TARGET_TIMEZONE="${INFRA_TIMEZONE:-UTC}"
ALLOW_NON_VM="${INFRA_ALLOW_NON_VM:-0}"
APPLY_UPGRADES="${INFRA_APPLY_UPGRADES:-0}"
HARDEN_SSH="${INFRA_HARDEN_SSH:-1}"
DISABLE_PASSWORD_SSH="${INFRA_DISABLE_PASSWORD_SSH:-0}"
EXPOSE_DEMO_PORT="${INFRA_EXPOSE_DEMO_PORT:-0}"
PASSWORDLESS_SUDO="${INFRA_OPERATOR_PASSWORDLESS_SUDO:-0}"

OS_FAMILY=""
OS_ID=""
OS_VERSION=""

log() {
  printf '[infra-provision] %s\n' "$*"
}

warn() {
  printf '[infra-provision] WARN: %s\n' "$*" >&2
}

die() {
  printf '[infra-provision] ERROR: %s\n' "$*" >&2
  exit 1
}

on_error() {
  local exit_code=$?
  printf '[infra-provision] ERROR: command failed on line %s: %s\n' "$1" "$2" >&2
  exit "$exit_code"
}

trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

usage() {
  cat <<'USAGE'
Usage: sudo ./scripts/provision.sh

Environment overrides:
  INFRA_ALLOW_NON_VM=1              Allow running outside VM detection.
  INFRA_HOSTNAME=infra-demo-vm      Hostname to set inside the VM.
  INFRA_TIMEZONE=UTC                Timezone to configure.
  INFRA_OPERATOR_USER=infraops      Non-root sudo-capable user.
  INFRA_APPLY_UPGRADES=1            Run full package upgrades.
  INFRA_DISABLE_PASSWORD_SSH=1      Disable SSH password login after keys exist.
  INFRA_EXPOSE_DEMO_PORT=1          Open demo port in firewall.
  INFRA_OPERATOR_PASSWORDLESS_SUDO=1 Add a managed NOPASSWD sudoers file.
USAGE
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

require_root() {
  if (( EUID != 0 )); then
    die "Run with sudo or as root: sudo ./scripts/provision.sh"
  fi
}

require_local_vm() {
  if [[ "$ALLOW_NON_VM" == "1" ]]; then
    warn "INFRA_ALLOW_NON_VM=1 set; skipping VM safety check."
    return
  fi

  if command -v systemd-detect-virt >/dev/null 2>&1; then
    if systemd-detect-virt --quiet --vm; then
      log "VM detected: $(systemd-detect-virt --vm)"
      return
    fi
  fi

  local product_name=""
  if [[ -r /sys/class/dmi/id/product_name ]]; then
    product_name="$(tr -d '\0' </sys/class/dmi/id/product_name || true)"
  fi

  case "$product_name" in
    *VirtualBox*|*VMware*|*KVM*|*QEMU*|*Hyper-V*|*UTM*|*Parallels*|*Bochs*)
      log "VM-like DMI product detected: $product_name"
      return
      ;;
  esac

  die "This assignment must run inside a local VM. Set INFRA_ALLOW_NON_VM=1 only for a disposable lab machine."
}

detect_os() {
  [[ -r /etc/os-release ]] || die "/etc/os-release not found"
  # shellcheck source=/dev/null
  . /etc/os-release
  OS_ID="${ID:-unknown}"
  OS_VERSION="${VERSION_ID:-unknown}"
  local id_like="${ID_LIKE:-}"

  case "$OS_ID $id_like" in
    *ubuntu*|*debian*)
      OS_FAMILY="debian"
      ;;
    *rocky*|*rhel*|*centos*|*fedora*)
      OS_FAMILY="redhat"
      ;;
    *)
      die "Unsupported distribution: ID=$OS_ID ID_LIKE=$id_like"
      ;;
  esac

  log "Detected OS: $OS_ID $OS_VERSION ($OS_FAMILY family)"
}

install_packages_debian() {
  export DEBIAN_FRONTEND=noninteractive
  log "Updating apt package index"
  apt-get update

  if [[ "$APPLY_UPGRADES" == "1" ]]; then
    log "Applying package upgrades"
    apt-get -y upgrade
  else
    log "Skipping full package upgrade; set INFRA_APPLY_UPGRADES=1 to enable it"
  fi

  apt-get install -y \
    ca-certificates \
    curl \
    iproute2 \
    openssh-server \
    python3 \
    sudo \
    ufw
}

install_packages_redhat() {
  local pkg_manager="dnf"
  if ! command -v dnf >/dev/null 2>&1; then
    pkg_manager="yum"
  fi

  log "Refreshing package metadata with $pkg_manager"
  "$pkg_manager" -y makecache

  if [[ "$APPLY_UPGRADES" == "1" ]]; then
    log "Applying package upgrades"
    "$pkg_manager" -y upgrade
  else
    log "Skipping full package upgrade; set INFRA_APPLY_UPGRADES=1 to enable it"
  fi

  "$pkg_manager" -y install \
    ca-certificates \
    curl \
    firewalld \
    iproute \
    openssh-server \
    python3 \
    sudo
}

install_packages() {
  case "$OS_FAMILY" in
    debian)
      install_packages_debian
      ;;
    redhat)
      install_packages_redhat
      ;;
  esac
}

configure_hostname_timezone() {
  if command -v hostnamectl >/dev/null 2>&1 && [[ -n "$TARGET_HOSTNAME" ]]; then
    local current_hostname
    current_hostname="$(hostnamectl --static 2>/dev/null || hostname)"
    if [[ "$current_hostname" != "$TARGET_HOSTNAME" ]]; then
      log "Setting hostname to $TARGET_HOSTNAME"
      hostnamectl set-hostname "$TARGET_HOSTNAME"
    else
      log "Hostname already set to $TARGET_HOSTNAME"
    fi
  fi

  if command -v timedatectl >/dev/null 2>&1 && [[ -n "$TARGET_TIMEZONE" ]]; then
    log "Setting timezone to $TARGET_TIMEZONE"
    timedatectl set-timezone "$TARGET_TIMEZONE"
  fi
}

ensure_group() {
  local group_name="$1"
  if getent group "$group_name" >/dev/null 2>&1; then
    return
  fi
  groupadd --system "$group_name"
}

ensure_users() {
  local nologin_shell="/usr/sbin/nologin"
  if command -v nologin >/dev/null 2>&1; then
    nologin_shell="$(command -v nologin)"
  elif [[ -x /sbin/nologin ]]; then
    nologin_shell="/sbin/nologin"
  fi

  ensure_group "$SERVICE_USER"

  if id "$SERVICE_USER" >/dev/null 2>&1; then
    log "Service user already exists: $SERVICE_USER"
  else
    log "Creating service user: $SERVICE_USER"
    useradd \
      --system \
      --gid "$SERVICE_USER" \
      --home-dir /var/lib/infra-demo \
      --shell "$nologin_shell" \
      --comment "Infra demo service account" \
      "$SERVICE_USER"
  fi

  if id "$OPERATOR_USER" >/dev/null 2>&1; then
    log "Operator user already exists: $OPERATOR_USER"
  else
    log "Creating operator user: $OPERATOR_USER"
    useradd \
      --create-home \
      --shell /bin/bash \
      --comment "Infrastructure operator account" \
      "$OPERATOR_USER"
  fi

  local admin_group="sudo"
  if [[ "$OS_FAMILY" == "redhat" ]]; then
    admin_group="wheel"
  fi
  usermod -aG "$admin_group" "$OPERATOR_USER"
  log "Added $OPERATOR_USER to $admin_group"

  local sudoers_file="/etc/sudoers.d/90-${OPERATOR_USER}-infra"
  if [[ "$PASSWORDLESS_SUDO" == "1" ]]; then
    log "Installing managed passwordless sudo rule for $OPERATOR_USER"
    printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$OPERATOR_USER" >"$sudoers_file"
    chmod 0440 "$sudoers_file"
    visudo -cf "$sudoers_file" >/dev/null
  elif [[ -f "$sudoers_file" ]]; then
    log "Removing managed passwordless sudo rule because INFRA_OPERATOR_PASSWORDLESS_SUDO is not enabled"
    rm -f "$sudoers_file"
  fi
}

install_project_files() {
  log "Installing project files under /opt, /etc, /var/log, and /var/lib"
  install -d -o root -g root -m 0755 /opt/infra-demo
  install -d -o root -g root -m 0755 /opt/infra-demo/app
  install -d -o root -g root -m 0755 /opt/infra-demo/scripts
  install -d -o root -g "$SERVICE_USER" -m 0750 /etc/infra-demo
  install -d -o "$SERVICE_USER" -g "$SERVICE_USER" -m 0750 /var/log/infra-demo
  install -d -o "$SERVICE_USER" -g "$SERVICE_USER" -m 0750 /var/lib/infra-demo

  install -o root -g root -m 0755 "$PROJECT_ROOT/app/infra_demo_server.py" /opt/infra-demo/app/infra_demo_server.py
  install -o root -g root -m 0755 "$PROJECT_ROOT/scripts/maintenance.sh" /opt/infra-demo/scripts/maintenance.sh
  install -o root -g root -m 0644 "$PROJECT_ROOT/README.md" /opt/infra-demo/README.md
  install -o root -g "$SERVICE_USER" -m 0640 "$PROJECT_ROOT/config/infra-demo.env" /etc/infra-demo/infra-demo.env

  touch /var/log/infra-demo/infra-demo.log /var/log/infra-demo/maintenance.log
  chown "$SERVICE_USER:$SERVICE_USER" /var/log/infra-demo/infra-demo.log /var/log/infra-demo/maintenance.log
  chmod 0640 /var/log/infra-demo/infra-demo.log /var/log/infra-demo/maintenance.log
}

install_systemd_units() {
  log "Installing and enabling systemd units"
  install -o root -g root -m 0644 "$PROJECT_ROOT/systemd/infra-demo.service" /etc/systemd/system/infra-demo.service
  install -o root -g root -m 0644 "$PROJECT_ROOT/systemd/infra-maintenance.service" /etc/systemd/system/infra-maintenance.service
  install -o root -g root -m 0644 "$PROJECT_ROOT/systemd/infra-maintenance.timer" /etc/systemd/system/infra-maintenance.timer

  systemctl daemon-reload
  systemctl enable --now infra-demo.service
  systemctl restart infra-demo.service
  systemctl enable --now infra-maintenance.timer
  systemctl start infra-maintenance.service || warn "Maintenance service did not run immediately; timer remains enabled."
}

configure_ssh_hardening() {
  if [[ "$HARDEN_SSH" != "1" ]]; then
    warn "SSH hardening skipped because INFRA_HARDEN_SSH is not 1"
    return
  fi

  log "Applying SSH safe defaults"
  install -d -o root -g root -m 0755 /etc/ssh/sshd_config.d

  local password_auth="yes"
  if [[ "$DISABLE_PASSWORD_SSH" == "1" ]]; then
    password_auth="no"
  fi

  cat >/etc/ssh/sshd_config.d/99-infra-baseline.conf <<EOF
# Managed by linux_project/scripts/provision.sh
PermitRootLogin no
PasswordAuthentication ${password_auth}
KbdInteractiveAuthentication no
X11Forwarding no
AllowTcpForwarding no
MaxAuthTries 3
ClientAliveInterval 300
ClientAliveCountMax 2
EOF

  local sshd_bin="/usr/sbin/sshd"
  if command -v sshd >/dev/null 2>&1; then
    sshd_bin="$(command -v sshd)"
  fi
  install -d -o root -g root -m 0755 /run/sshd
  "$sshd_bin" -t

  systemctl enable --now ssh.service >/dev/null 2>&1 || systemctl enable --now sshd.service >/dev/null 2>&1 || true
  systemctl try-restart ssh.service >/dev/null 2>&1 || systemctl try-restart sshd.service >/dev/null 2>&1 || true
}

demo_port() {
  # shellcheck source=/dev/null
  . "$PROJECT_ROOT/config/infra-demo.env"
  printf '%s\n' "${INFRA_DEMO_PORT:-8080}"
}

configure_firewall_debian() {
  local port="$1"
  log "Configuring UFW firewall"
  ufw default deny incoming
  ufw default allow outgoing
  ufw allow 22/tcp comment 'infra baseline ssh' >/dev/null || true

  if [[ "$EXPOSE_DEMO_PORT" == "1" ]]; then
    ufw allow "${port}/tcp" comment 'infra demo service' >/dev/null || true
  fi

  ufw --force enable
}

configure_firewall_redhat() {
  local port="$1"
  log "Configuring firewalld"
  systemctl enable --now firewalld
  firewall-cmd --permanent --add-service=ssh >/dev/null

  if [[ "$EXPOSE_DEMO_PORT" == "1" ]]; then
    firewall-cmd --permanent --add-port="${port}/tcp" >/dev/null
  else
    firewall-cmd --permanent --remove-port="${port}/tcp" >/dev/null 2>&1 || true
  fi

  firewall-cmd --reload >/dev/null
}

configure_firewall() {
  local port
  port="$(demo_port)"

  case "$OS_FAMILY" in
    debian)
      configure_firewall_debian "$port"
      ;;
    redhat)
      configure_firewall_redhat "$port"
      ;;
  esac
}

disable_unused_services() {
  log "Disabling common unused desktop/discovery services when present"
  local unit
  for unit in avahi-daemon.service cups.service; do
    if systemctl list-unit-files "$unit" 2>/dev/null | awk '{print $1}' | grep -qx "$unit"; then
      systemctl disable --now "$unit" >/dev/null 2>&1 || warn "Could not disable $unit"
    fi
  done
}

show_summary() {
  log "Provisioning complete"
  systemctl --no-pager --full status infra-demo.service || true
  printf '\nNext checks:\n'
  printf '  sudo ./scripts/validate.sh\n'
  printf '  curl -i http://127.0.0.1:%s/health\n' "$(demo_port)"
  printf '  sudo reboot, then run sudo ./scripts/validate.sh again\n'
}

main() {
  require_root
  require_local_vm
  detect_os
  install_packages
  configure_hostname_timezone
  ensure_users
  install_project_files
  configure_ssh_hardening
  configure_firewall
  disable_unused_services
  install_systemd_units
  show_summary
}

main "$@"
