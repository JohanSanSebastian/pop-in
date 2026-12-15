#!/usr/bin/env bash
# Module: minecraft — a Paper server, managed as a plain Docker container.
#
#   pop-in add minecraft
#
# Not a Dokku app: Minecraft speaks raw TCP on 25565, and Dokku/the Cloudflare
# Tunnel only carry HTTP. Players reach it one of two ways:
#   - same Wi-Fi: <this box's IP>:25565
#   - internet:   playit.gg (no port forwarding). Set PLAYIT_SECRET_KEY in the
#                 config and pop-in runs the playit agent for you.
#
# The world lives in the minecraft storage dir, so nightly backups include it
# (backup.sh flushes the world to disk first).
# Settings (all optional) in pop-in.conf: MC_TYPE MC_VERSION MC_MEMORY
# MC_ONLINE_MODE MC_MOTD MC_MAX_PLAYERS MC_PORT PLAYIT_SECRET_KEY
# shellcheck disable=SC2034  # read by `pop-in list` via grep
MODULE_DESC="Minecraft server (Paper), optional playit.gg tunnel"

MC_CONTAINER=pop-in-minecraft
PLAYIT_CONTAINER=pop-in-playit

module_install() {
  local dir mem port limit_mb
  dir="$(storage_dir minecraft)/data"
  mem="${MC_MEMORY:-2G}"
  # Container cap = Java heap + 512 MB for the JVM itself.
  case "$mem" in
    *[Gg]) limit_mb=$(( ${mem%[Gg]} * 1024 + 512 ));;
    *[Mm]) limit_mb=$(( ${mem%[Mm]} + 512 ));;
    *) die "MC_MEMORY must look like 2G or 1536M (got '$mem')";;
  esac
  port="${MC_PORT:-25565}"
  mkdir -p "$dir"
  chown -R 1000:1000 "$dir"

  # Recreate the container so changed settings apply; the world is on disk.
  docker rm -f "$MC_CONTAINER" >/dev/null 2>&1 || true
  log "starting Minecraft (${MC_TYPE:-PAPER} ${MC_VERSION:-LATEST}, ${mem} RAM)"
  docker run -d --name "$MC_CONTAINER" \
    --restart unless-stopped \
    -p "${PLAYIT_SECRET_KEY:+127.0.0.1:}$port:25565" \
    -v "$dir:/data" \
    -e EULA=TRUE \
    -e TYPE="${MC_TYPE:-PAPER}" \
    -e VERSION="${MC_VERSION:-LATEST}" \
    -e MEMORY="$mem" \
    -e ONLINE_MODE="${MC_ONLINE_MODE:-TRUE}" \
    -e MOTD="${MC_MOTD:-A pop-in server}" \
    -e MAX_PLAYERS="${MC_MAX_PLAYERS:-10}" \
    -e TZ="$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)" \
    -e USE_AIKAR_FLAGS=true \
    --memory "${limit_mb}m" \
    --label pop-in.module=minecraft \
    itzg/minecraft-server:latest >/dev/null
  ok "Minecraft container started (first start downloads the server: 2–5 min)"
  local online="${MC_ONLINE_MODE:-TRUE}"
  if [[ "${online^^}" == FALSE ]]; then
    warn "MC_ONLINE_MODE=FALSE (cracked clients allowed): anyone can join under any name."
    warn "  Protect it: docker exec $MC_CONTAINER rcon-cli whitelist on"
    warn "              docker exec $MC_CONTAINER rcon-cli whitelist add <name>"
  fi

  if [[ -n "${PLAYIT_SECRET_KEY:-}" ]]; then
    docker rm -f "$PLAYIT_CONTAINER" >/dev/null 2>&1 || true
    docker run -d --name "$PLAYIT_CONTAINER" \
      --restart unless-stopped --network host \
      -e SECRET_KEY="$PLAYIT_SECRET_KEY" \
      --label pop-in.module=minecraft \
      ghcr.io/playit-cloud/playit-agent:latest >/dev/null
    ok "playit agent running — in playit.gg add a Minecraft Java tunnel to 127.0.0.1:$port"
  else
    echo "   Same Wi-Fi: connect to $(hostname -I | awk '{print $1}'):$port"
    echo "   From the internet: set PLAYIT_SECRET_KEY (playit.gg → Agents → Add, Docker)"
    echo "   in /etc/pop-in/pop-in.conf, then run: pop-in add minecraft"
  fi
  echo "   Console:  docker exec -it $MC_CONTAINER rcon-cli"
  echo "   Logs:     docker logs -f $MC_CONTAINER"
}

module_remove() {
  docker rm -f "$MC_CONTAINER" "$PLAYIT_CONTAINER" >/dev/null 2>&1 || true
  ok "Minecraft stopped; world kept in $(storage_dir minecraft)/data"
}
