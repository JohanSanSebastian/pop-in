#!/usr/bin/env bash
# Shared helpers for lemonpepper scripts. Source, don't execute.

LP_ROOT="${LP_ROOT:-/opt/lemonpepper}"
LP_CONF="${LP_CONF:-/etc/lemonpepper/lemonpepper.conf}"
LP_STATE="${LP_STATE:-/var/lib/lemonpepper}"   # installed-modules registry lives here

c_blue=$'\e[34m'; c_green=$'\e[32m'; c_yellow=$'\e[33m'; c_red=$'\e[31m'; c_off=$'\e[0m'
log()  { echo "${c_blue}==>${c_off} $*"; }
ok()   { echo "${c_green} ✓${c_off} $*"; }
warn() { echo "${c_yellow} !${c_off} $*" >&2; }
die()  { echo "${c_red} ✗${c_off} $*" >&2; exit 1; }

require_root() { [[ $EUID -eq 0 ]] || die "run as root (sudo)"; }

load_config() {
  [[ -f "$LP_CONF" ]] || die "no config at $LP_CONF (copy lemonpepper.conf.example there)"
  # shellcheck source=/dev/null
  source "$LP_CONF"
  [[ -n "${DOMAIN:-}" && "$DOMAIN" != "example.com" ]] || die "set DOMAIN in $LP_CONF"
  DEFAULT_MEMORY_LIMIT="${DEFAULT_MEMORY_LIMIT:-512m}"
  BACKUP_DIR="${BACKUP_DIR:-/var/backups/lemonpepper}"
  BACKUP_KEEP="${BACKUP_KEEP:-7}"
}

app_exists() { dokku apps:exists "$1" &>/dev/null; }

# Persistent storage dir for an app, managed by Dokku
storage_dir() { echo "/var/lib/dokku/data/storage/$1"; }

# deploy_image_app <app> <image> <container_port> [memory]
# Creates (or updates) a Dokku app that runs a prebuilt Docker image,
# routed on http://<app>.$DOMAIN through the tunnel.
# Callers set env/mounts between `ensure_app` and `deploy_image`.
ensure_app() {
  local app="$1"
  if app_exists "$app"; then
    ok "app $app exists"
  else
    dokku apps:create "$app" >/dev/null
    ok "created app $app"
  fi
  dokku domains:set "$app" "$app.$DOMAIN" >/dev/null
}

deploy_image() {
  local app="$1" image="$2" port="$3" mem="${4:-$DEFAULT_MEMORY_LIMIT}"
  dokku ports:set "$app" "http:80:$port" >/dev/null
  dokku resource:limit --memory "$mem" "$app" >/dev/null
  log "deploying $image -> $app.$DOMAIN"
  dokku git:from-image "$app" "$image" || dokku ps:rebuild "$app"
  ok "$app is live at https://$app.$DOMAIN"
}

mark_installed()   { mkdir -p "$LP_STATE"; touch "$LP_STATE/module.$1"; }
unmark_installed() { rm -f "$LP_STATE/module.$1"; }
is_installed()     { [[ -f "$LP_STATE/module.$1" ]]; }
installed_modules() {
  local f
  for f in "$LP_STATE"/module.*; do [[ -e "$f" ]] && echo "${f##*/module.}"; done
}
