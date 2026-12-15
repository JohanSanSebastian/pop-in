# Changelog

All notable changes to this project. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Security
- CLI validates module, app and link names, so `sudo pop-in add|link` can no longer reach outside
  pop-in's directories (root code execution / file write).
- `pop-in run` refuses to redeploy module apps or apps with custom docker-options (e.g. `monitor`,
  which has the Docker socket).
- Link URLs must be plain `http(s)://` and are quoted in the dashboard config (no `javascript:` or YAML
  injection).
- nginx listens on loopback only, so the LAN can't bypass Cloudflare Access.
- Minecraft binds to loopback when a playit.gg agent is used.
- `restore` keeps env values intact and skips mounts outside Dokku storage.
- Backups are written with umask 077.
- `pop-in logs` validates the app name; the MCP server's input checks reject trailing newlines,
  non-ASCII digits and images starting with `-`.

### Changed
- `monitor` is no longer in the default `MODULES`.
- `mcp/sudoers.example` uses a `YOUR_USER` placeholder.

### Added
- Setup guide, contributing guide, security policy, issue/PR templates and CI (shellcheck).
- README banner and new layout.
- Web UI (`ui/server.py`): standard-library Python, on a private Unix socket, opened through an SSH
  forward. Same actions as the MCP server.

## [0.1.0]

### Added
- Installer: Dokku, Cloudflare Tunnel wildcard, low-spec tuning, nightly backups, power-loss recovery.
- `pop-in` CLI: status, list, add/remove, run, link/unlink, sync, logs, backup/restore, doctor, fix-proxy.
- Modules: homepage, monitor, n8n, minecraft.
- MCP server for managing the box from Claude.
