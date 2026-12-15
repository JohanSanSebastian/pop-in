#!/usr/bin/env bash
# Make the box come back by itself after a sudden power cut.
#
# What goes wrong after an unclean shutdown, and what this script does about it:
#   1. Dokku's nginx keeps the OLD container IPs. Docker hands out new ones on
#      boot, so every app returns 502 until `dokku proxy:build-config --all`.
#      -> installs lemonpepper-proxy-fix.service, which rebuilds the config once
#         Dokku has finished restarting the apps.
#   2. An unclean shutdown can trigger a filesystem check that waits at a prompt.
#      With no monitor attached, the box just sits there.
#      -> adds fsck.repair=yes to the kernel command line.
#   3. Containers started outside Dokku (docker run ...) stay down if they have
#      no restart policy.
#      -> warns about them (doesn't change them).
# Safe to re-run.
set -euo pipefail
source "${LP_ROOT:-/opt/lemonpepper}/lib/common.sh"
require_root
load_config

delay="${BOOT_PROXY_DELAY:-180}"

# --- 1. rebuild Dokku's nginx config after boot -----------------------------
cat > /etc/systemd/system/lemonpepper-proxy-fix.service <<UNIT
[Unit]
Description=lemonpepper: rebuild Dokku nginx config after boot (stale container IPs)
After=docker.service nginx.service network-online.target dokku-redeploy.service
Wants=docker.service network-online.target

[Service]
Type=oneshot
# Wait for Dokku to finish restarting apps; on a slow HDD this takes minutes.
# Running too early is useless: the apps restart again and get new IPs.
ExecStartPre=/bin/sleep ${delay}
ExecStart=/usr/bin/dokku proxy:build-config --all
ExecStartPost=/bin/systemctl reload nginx

[Install]
WantedBy=multi-user.target
UNIT
# Older hand-made name for the same fix; replace it so it doesn't run twice.
if [[ -f /etc/systemd/system/dokku-proxy-fix.service ]]; then
  systemctl disable --quiet dokku-proxy-fix 2>/dev/null || true
  mv /etc/systemd/system/dokku-proxy-fix.service /etc/systemd/system/dokku-proxy-fix.service.disabled
  warn "replaced old dokku-proxy-fix.service with lemonpepper-proxy-fix.service"
fi
systemctl daemon-reload
systemctl enable --quiet lemonpepper-proxy-fix
ok "nginx config is rebuilt ${delay}s after boot (lemonpepper-proxy-fix.service)"
systemctl is-enabled --quiet dokku-redeploy 2>/dev/null \
  && ok "dokku-redeploy enabled (restarts apps on boot)" \
  || warn "dokku-redeploy not enabled — apps may not restart on boot: systemctl enable dokku-redeploy"

# --- 2. repair the filesystem without waiting at a prompt -------------------
if grep -qw 'fsck.repair=yes' /proc/cmdline 2>/dev/null; then
  ok "fsck.repair=yes already active"
elif command -v kernelstub &>/dev/null; then
  kernelstub -a "fsck.repair=yes" >/dev/null
  ok "fsck.repair=yes added (kernelstub, applies next boot)"
elif [[ -f /etc/default/grub ]]; then
  if ! grep -q 'fsck.repair=yes' /etc/default/grub; then
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="/&fsck.repair=yes /' /etc/default/grub
    update-grub >/dev/null 2>&1
  fi
  ok "fsck.repair=yes set in GRUB (applies next boot)"
elif compgen -G "/boot/efi/loader/entries/*.conf" >/dev/null; then
  sed -i '/^options/{/fsck.repair=yes/!s/$/ fsck.repair=yes/}' /boot/efi/loader/entries/*.conf
  ok "fsck.repair=yes added to systemd-boot entries (applies next boot)"
else
  warn "couldn't find the bootloader — add fsck.repair=yes to the kernel command line yourself"
fi

# --- 3. containers outside Dokku without a restart policy -------------------
if command -v docker &>/dev/null; then
  missing=""
  for c in $(docker ps -aq); do
    # Dokku manages its own containers; only look at the rest.
    [[ -n "$(docker inspect -f '{{index .Config.Labels "com.dokku.app-name"}}' "$c")" ]] && continue
    policy="$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$c")"
    if [[ -z "$policy" || "$policy" == no ]]; then
      missing+=" $(docker inspect -f '{{.Name}}' "$c" | tr -d /)"
    fi
  done
  if [[ -n "$missing" ]]; then
    warn "these containers won't start after a reboot:$missing"
    warn "  fix: docker update --restart unless-stopped$missing"
  else
    ok "all non-Dokku containers have a restart policy"
  fi
fi

# --- things a script can't do -----------------------------------------------
echo
log "Do these by hand once:"
echo "   - BIOS: set 'AC Power Recovery' (or 'Restore on AC power loss') to On"
echo "   - Router: reserve a fixed IP for this box so SSH by name keeps working"
echo "   - Test: sudo reboot, then wait ~${delay}s+boot time; lemonpepper doctor should be all green"
