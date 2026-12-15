#!/usr/bin/env bash
# Installs cloudflared and runs it as a service with your tunnel token.
#
# The tunnel itself is configured once in the Cloudflare dashboard
# (see docs/cloudflare.md): a single wildcard public hostname
#   *.your-domain  ->  http://localhost:80
# plus a proxied wildcard DNS record. After that, every Dokku app is
# reachable at <app>.your-domain with no per-app Cloudflare changes.
set -euo pipefail
source "${LP_ROOT:-/opt/lemonpepper}/lib/common.sh"
require_root
load_config

if ! command -v cloudflared &>/dev/null; then
  log "installing cloudflared from Cloudflare's apt repo"
  mkdir -p /usr/share/keyrings
  curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg \
    -o /usr/share/keyrings/cloudflare-main.gpg
  echo "deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main" \
    > /etc/apt/sources.list.d/cloudflared.list
  apt-get update -qq && apt-get install -y -qq cloudflared
fi
ok "cloudflared $(cloudflared --version 2>/dev/null | awk '{print $3}')"

# The token lives in a root-only file that the service reads on every start.
# Don't trust "the service is running right now": a tunnel started by hand, or a
# unit pointing at a token file that doesn't exist, works until the first reboot
# and then the whole box is offline.
TOKEN_FILE=/etc/cloudflared/token
if [[ -n "${CF_TUNNEL_TOKEN:-}" ]]; then
  install -d -m 755 /etc/cloudflared
  ( umask 077; printf '%s' "$CF_TUNNEL_TOKEN" > "$TOKEN_FILE" )
  ok "tunnel token stored in $TOKEN_FILE (root only)"
elif [[ ! -s "$TOKEN_FILE" ]]; then
  if systemctl is-active --quiet cloudflared; then
    warn "cloudflared is running but $TOKEN_FILE is missing — it will NOT come back after a reboot"
  fi
  warn "set CF_TUNNEL_TOKEN in $LP_CONF (see docs/cloudflare.md) and re-run"
  exit 0
fi

cat > /etc/systemd/system/cloudflared.service <<UNIT
[Unit]
Description=Cloudflare Tunnel client (lemonpepper)
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
ExecStart=$(command -v cloudflared) --no-autoupdate tunnel run --token-file $TOKEN_FILE
Restart=always
RestartSec=5s
TimeoutStartSec=0

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --quiet cloudflared
systemctl restart cloudflared
sleep 5
systemctl is-active --quiet cloudflared \
  && ok "cloudflared service running, starts on boot" \
  || { warn "cloudflared failed to start: journalctl -u cloudflared -n 30"; exit 1; }

# Sanity check: does the wildcard reach Dokku?
probe="lp-probe-$RANDOM.$DOMAIN"
code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://$probe" || true)"
case "$code" in
  404|502|503) ok "wildcard *.$DOMAIN reaches the box (HTTP $code for an unknown app is expected)";;
  000)         warn "https://$probe unreachable — check the wildcard DNS record and public hostname";;
  *)           ok "wildcard answered HTTP $code";;
esac
