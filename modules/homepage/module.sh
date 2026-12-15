#!/usr/bin/env bash
# Module: homepage — dashboard at homepage.$DOMAIN (https://gethomepage.dev)
# Every app lemonpepper knows about is added as a tile by `lemonpepper sync`.
MODULE_DESC="Dashboard with a tile for every app"

module_install() {
  local app=homepage dir; dir="$(storage_dir homepage)"
  ensure_app "$app"
  dokku storage:ensure-directory "$app" >/dev/null
  mkdir -p "$dir/config"
  # Starter config only if none exists — your edits are never overwritten.
  [[ -f "$dir/config/settings.yaml" ]] || cp "$LP_ROOT/modules/homepage/settings.yaml" "$dir/config/"
  [[ -f "$dir/config/widgets.yaml"  ]] || cp "$LP_ROOT/modules/homepage/widgets.yaml"  "$dir/config/"
  chown -R 1000:1000 "$dir"
  dokku storage:mount "$app" "$dir/config:/app/config" 2>/dev/null || true
  dokku config:set --no-restart "$app" HOMEPAGE_ALLOWED_HOSTS="homepage.$DOMAIN" >/dev/null
  deploy_image "$app" "ghcr.io/gethomepage/homepage:latest" 3000 256m
}

module_remove() {
  dokku apps:destroy homepage --force
}
