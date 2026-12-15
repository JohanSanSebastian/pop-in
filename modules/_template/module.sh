#!/usr/bin/env bash
# Module template. Copy this folder to modules/<name>/ and edit.
#
# A module is a bash file defining two functions. They run as root with
# lib/common.sh loaded and the config sourced, so you can use:
#   ensure_app <app>                          create app + set <app>.$DOMAIN
#   deploy_image <app> <image> <port> [mem]   route port, cap memory, deploy
#   storage_dir <app>                         persistent dir for mounts
#   $DOMAIN, $DEFAULT_MEMORY_LIMIT, log/ok/warn/die
#
# Anything under storage_dir is included in nightly backups automatically.
# shellcheck disable=SC2034  # read by `pop-in list` via grep
MODULE_DESC="One-line description shown in \`pop-in list\`"

module_install() {
  local app=myapp
  ensure_app "$app"
  dokku storage:ensure-directory "$app" >/dev/null
  dokku storage:mount "$app" "$(storage_dir "$app"):/data" 2>/dev/null || true
  dokku config:set --no-restart "$app" SOME_SETTING=value >/dev/null
  deploy_image "$app" "someorg/someimage:latest" 8080
}

module_remove() {
  dokku apps:destroy myapp --force
}
