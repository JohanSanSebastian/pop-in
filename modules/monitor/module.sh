#!/usr/bin/env bash
# Module: monitor — live CPU / RAM / disk / per-container usage at monitor.$DOMAIN
# Uses Glances in web mode. Swap in your own page by changing the image.
# shellcheck disable=SC2034  # read by `pop-in list` via grep
MODULE_DESC="Live resource usage (Glances)"

module_install() {
  local app=monitor
  ensure_app "$app"
  dokku config:set --no-restart "$app" GLANCES_OPT="-w" >/dev/null
  # See host processes and container stats. The socket is root-equivalent even with :ro.
  dokku docker-options:add "$app" deploy "--pid=host" 2>/dev/null || true
  dokku docker-options:add "$app" deploy "-v /var/run/docker.sock:/var/run/docker.sock:ro" 2>/dev/null || true
  deploy_image "$app" "nicolargo/glances:latest-full" 61208 256m
  warn "monitor is public by default — put it behind Cloudflare Access (docs/cloudflare.md)"
}

module_remove() {
  dokku apps:destroy monitor --force
}
