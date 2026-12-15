#!/usr/bin/env bash
# Restore a pop-in backup onto a fresh install (run install.sh first).
#   pop-in restore /var/backups/pop-in/pop-in-YYYYmmdd-HHMMSS.tar.gz
set -euo pipefail
source "${POPIN_ROOT:-/opt/pop-in}/lib/common.sh"
require_root
load_config

archive="${1:?usage: pop-in restore <archive.tar.gz>}"
[[ -f "$archive" ]] || die "no such file: $archive"
read -r -p "Restore $archive? Existing app storage will be overwritten. [y/N] " yn
[[ "$yn" =~ ^[Yy]$ ]] || exit 0

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
tar -xzf "$archive" -C "$work"

[[ -d "$work/var/lib/dokku/data/storage" ]] && cp -a "$work/var/lib/dokku/data/storage/." /var/lib/dokku/data/storage/
[[ -d "$work/${POPIN_STATE#/}" ]] && { mkdir -p "$POPIN_STATE"; cp -a "$work/${POPIN_STATE#/}/." "$POPIN_STATE/"; }

for d in "$work"/apps/*/; do
  app="$(basename "$d")"
  log "restoring $app"
  app_exists "$app" || dokku apps:create "$app" >/dev/null
  if [[ -s "$d/env" ]]; then
    # One argument per line: values with spaces or * stay intact.
    mapfile -t envs < <(grep -v '^#' "$d/env")
    dokku config:set --no-restart "$app" "${envs[@]}" >/dev/null || warn "env for $app needs a manual look"
  fi
  # shellcheck disable=SC2046  # space-separated lists, splitting intended
  [[ -s "$d/domains" ]] && dokku domains:set "$app" $(cat "$d/domains") >/dev/null
  # shellcheck disable=SC2046
  [[ -s "$d/ports"   ]] && dokku ports:set "$app" $(cat "$d/ports") >/dev/null
  if [[ -s "$d/mounts" ]]; then
    for m in $(cat "$d/mounts"); do
      [[ "$m" == -v ]] && continue
      # A tampered archive must not mount host paths (e.g. /:/host) into an app.
      if [[ "$m" != /var/lib/dokku/data/storage/* || "$m" == *..* ]]; then
        warn "skipping mount outside Dokku storage: $m"; continue
      fi
      dokku storage:mount "$app" "$m" 2>/dev/null || true
    done
  fi
  if [[ -s "$d/image" ]]; then
    dokku git:from-image "$app" "$(cat "$d/image")" || warn "redeploy $app manually"
  else
    warn "$app was git-pushed, not an image — push it again to redeploy"
  fi
done
pop-in sync
ok "restore finished — run: pop-in doctor"
