#!/usr/bin/env bash
# lemonpepper installer: old laptop -> home cloud behind a Cloudflare Tunnel.
#
#   git clone https://github.com/<you>/lemonpepper && cd lemonpepper
#   sudo mkdir -p /etc/lemonpepper && sudo cp lemonpepper.conf.example /etc/lemonpepper/lemonpepper.conf
#   sudo nano /etc/lemonpepper/lemonpepper.conf
#   sudo ./install.sh
#
# Safe to re-run: every step checks before changing anything.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SRC/lib/common.sh"

require_root
load_config

log "1/7 copying lemonpepper to $LP_ROOT"
if [[ "$SRC" != "$LP_ROOT" ]]; then
  mkdir -p "$LP_ROOT"
  cp -a "$SRC/." "$LP_ROOT/"
fi
ln -sf "$LP_ROOT/cli/lemonpepper" /usr/local/bin/lemonpepper
ok "lemonpepper CLI on PATH"

log "2/7 low-spec tuning"
bash "$LP_ROOT/tuning/lowspec.sh"

log "3/7 Dokku"
if command -v dokku &>/dev/null; then
  ok "Dokku already installed ($(dokku version))"
else
  tmp="$(mktemp -d)"
  if [[ -n "${DOKKU_TAG:-}" ]]; then
    url="https://dokku.com/install/$DOKKU_TAG/bootstrap.sh"
  else
    url="https://dokku.com/bootstrap.sh"
  fi
  wget -qO "$tmp/bootstrap.sh" "$url"
  DOKKU_TAG="${DOKKU_TAG:-}" bash "$tmp/bootstrap.sh"
  rm -rf "$tmp"
  ok "Dokku installed"
fi
dokku domains:set-global "$DOMAIN" >/dev/null
ok "global domain: $DOMAIN"
# The tunnel terminates TLS at Cloudflare, so Dokku only serves plain HTTP on :80.

log "4/7 Cloudflare Tunnel"
bash "$LP_ROOT/tunnel/setup.sh"

log "5/7 backups"
bash "$LP_ROOT/backups/install-cron.sh"

log "6/7 power-loss recovery"
bash "$LP_ROOT/resilience/boot.sh"

log "7/7 modules: ${MODULES:-none}"
for m in ${MODULES:-}; do
  lemonpepper add "$m"
done

echo
ok "done. Open https://homepage.$DOMAIN"
echo "   Next: lemonpepper doctor   |   lemonpepper add <module>   |   lemonpepper status"
