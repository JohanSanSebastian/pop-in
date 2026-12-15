#!/usr/bin/env bash
# Module: n8n — workflow automation at n8n.$DOMAIN
#
#   pop-in add n8n
#
# Data (workflows, credentials, SQLite DB) lives in the app's storage dir,
# so nightly backups include it. The encryption key is generated once and
# reused on every re-install — losing it makes saved credentials unreadable.
# shellcheck disable=SC2034  # read by `pop-in list` via grep
MODULE_DESC="n8n workflow automation"

module_install() {
  local app=n8n dir key tz
  dir="$(storage_dir n8n)"
  ensure_app "$app"
  dokku storage:ensure-directory "$app" >/dev/null
  mkdir -p "$dir"
  chown -R 1000:1000 "$dir"   # n8n runs as the "node" user (uid 1000)
  dokku storage:mount "$app" "$dir:/home/node/.n8n" 2>/dev/null || true

  # Keep the existing encryption key: from Dokku config, else from n8n's own
  # config file (data restored from a backup), else make a new one.
  key="$(dokku config:get "$app" N8N_ENCRYPTION_KEY 2>/dev/null || true)"
  if [[ -z "$key" && -f "$dir/config" ]]; then
    key="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("encryptionKey",""))' "$dir/config" 2>/dev/null || true)"
  fi
  [[ -n "$key" ]] || key="$(openssl rand -hex 24)"

  tz="${N8N_TIMEZONE:-$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)}"

  dokku config:set --no-restart "$app" \
    N8N_ENCRYPTION_KEY="$key" \
    N8N_HOST="n8n.$DOMAIN" \
    N8N_PORT=5678 \
    N8N_PROTOCOL=https \
    N8N_PROXY_HOPS=1 \
    WEBHOOK_URL="https://n8n.$DOMAIN/" \
    N8N_EDITOR_BASE_URL="https://n8n.$DOMAIN/" \
    GENERIC_TIMEZONE="$tz" TZ="$tz" \
    N8N_RUNNERS_ENABLED=true \
    N8N_DIAGNOSTICS_ENABLED=false \
    N8N_PERSONALIZATION_ENABLED=false \
    EXECUTIONS_DATA_PRUNE=true \
    EXECUTIONS_DATA_MAX_AGE="${N8N_KEEP_EXECUTIONS_HOURS:-168}" >/dev/null

  deploy_image "$app" "docker.n8n.io/n8nio/n8n:${N8N_VERSION:-latest}" 5678 "${N8N_MEMORY:-1g}"
  echo "   Open https://n8n.$DOMAIN and create the owner account. Do it now:"
  echo "   until someone does, anyone who finds the URL can claim it."
}

module_remove() {
  dokku apps:destroy n8n --force
  ok "n8n removed; workflows and credentials kept in $(storage_dir n8n)"
}
