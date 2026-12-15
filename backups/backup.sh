#!/usr/bin/env bash
# Snapshot everything needed to rebuild the box:
#   - Dokku persistent storage (/var/lib/dokku/data/storage)
#   - each app's env config, domains, ports, image
#   - lemonpepper state (installed modules, links) and config
# Keeps the newest $BACKUP_KEEP archives.
set -euo pipefail
source "${LP_ROOT:-/opt/lemonpepper}/lib/common.sh"
require_root
load_config

stamp="$(date +%Y%m%d-%H%M%S)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$BACKUP_DIR" "$work/apps"

for app in $(dokku apps:list 2>/dev/null | tail -n +2); do
  d="$work/apps/$app"; mkdir -p "$d"
  dokku config:export --format envfile "$app" > "$d/env" 2>/dev/null || true
  dokku domains:report "$app" --domains-app-vhosts > "$d/domains" 2>/dev/null || true
  dokku ports:report "$app" --ports-map > "$d/ports" 2>/dev/null || true
  dokku git:report "$app" --git-source-image > "$d/image" 2>/dev/null || true
  dokku storage:report "$app" --storage-deploy-mounts > "$d/mounts" 2>/dev/null || true
done
chmod -R go-rwx "$work"   # env files hold secrets

archive="$BACKUP_DIR/lemonpepper-$stamp.tar.gz"
paths=()
for p in /var/lib/dokku/data/storage "$LP_STATE" "$LP_CONF"; do
  [[ -e "$p" ]] && paths+=("${p#/}")
done
tar -czf "$archive" -C "$work" apps -C / "${paths[@]}"
chmod 600 "$archive"
ok "backup: $archive ($(du -h "$archive" | cut -f1))"

# Rotate
ls -1t "$BACKUP_DIR"/lemonpepper-*.tar.gz | tail -n +$((BACKUP_KEEP + 1)) | xargs -r rm -f
