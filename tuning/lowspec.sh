#!/usr/bin/env bash
# Presets for old hardware: little RAM, spinning HDD.
# Only adds things that are missing; never overwrites your existing config.
set -euo pipefail
source "${LP_ROOT:-/opt/lemonpepper}/lib/common.sh"
require_root
load_config

# Swap: without it, an 8 GB box OOM-kills containers during builds.
if [[ -z "$(swapon --show --noheadings)" ]]; then
  fallocate -l "${SWAP_SIZE:-4G}" /swapfile
  chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  ok "swapfile ${SWAP_SIZE:-4G} created"
else
  ok "swap already present"
fi

# Prefer RAM, swap only under pressure (HDD swap is slow).
echo 'vm.swappiness=10' > /etc/sysctl.d/90-lemonpepper.conf
sysctl -q -p /etc/sysctl.d/90-lemonpepper.conf
ok "vm.swappiness=10"

# Cap the systemd journal so logs can't fill the disk.
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/lemonpepper.conf <<EOF
[Journal]
SystemMaxUse=${JOURNALD_MAX:-200M}
EOF
systemctl restart systemd-journald
ok "journald capped at ${JOURNALD_MAX:-200M}"

# Rotate container logs. Only written if you have no daemon.json yet.
if [[ ! -f /etc/docker/daemon.json ]]; then
  mkdir -p /etc/docker
  cat > /etc/docker/daemon.json <<EOF
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "${DOCKER_LOG_MAX_SIZE:-10m}", "max-file": "${DOCKER_LOG_MAX_FILES:-3}" }
}
EOF
  systemctl is-active --quiet docker && systemctl restart docker
  ok "docker log rotation set"
else
  warn "/etc/docker/daemon.json exists — leaving it alone (add log-opts yourself)"
fi

# Laptop used as a server: don't suspend when the lid closes.
if [[ -f /etc/systemd/logind.conf ]]; then
  mkdir -p /etc/systemd/logind.conf.d
  printf '[Login]\nHandleLidSwitch=ignore\nHandleLidSwitchExternalPower=ignore\n' \
    > /etc/systemd/logind.conf.d/lemonpepper.conf
  ok "lid close won't suspend (applies after reboot)"
fi
