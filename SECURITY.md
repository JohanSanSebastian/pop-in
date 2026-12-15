# Security policy

## Reporting a vulnerability

Please **don't open a public issue**. Report it privately through
[GitHub security advisories](https://github.com/JohanSanSebastian/lemonpepper/security/advisories/new).

Include what an attacker needs (network position, which user, which config) and the steps to
reproduce. You'll get a reply within a week. Fixes go out on `main` and are listed in the
[changelog](CHANGELOG.md).

## Supported versions

Only the latest `main` is supported. Upgrade with `git pull && sudo ./install.sh`.

## What's in scope

- The pop-in scripts, CLI, modules, MCP server and web UI (`ui/server.py`) in this repo
- Privilege escalation from the MCP user through the sudoers rules in `mcp/sudoers.example`
- Anything that makes a private app or secret reachable from the internet or the LAN

Bugs in Dokku, cloudflared, Docker or the module images (Homepage, Glances, n8n, …) belong upstream.

## Security model, in short

- **Public by default.** Every app under `*.your-domain` is on the internet. Protect admin UIs with
  Cloudflare Access ([setup guide, step 6](docs/setup.md#6-lock-it-down)).
- **nginx listens on loopback only**, so the LAN can't bypass Access.
- **The MCP user is not root.** sudoers allows a fixed set of `pop-in` subcommands. The CLI validates
  every argument itself, because the user can call `sudo pop-in …` directly.
- **The web UI listens on a Unix socket** in a directory only your user can open (`~/.pop-in`, 0700),
  so other local users and containers can't reach it; you reach it through an SSH forward. It checks
  the Host header and a CSRF token, so other sites open in your browser can't trigger actions.
- **`monitor` gets the Docker socket**, which is root-equivalent. Only install it behind Access.
- **Secrets** live in `/etc/pop-in/pop-in.conf` and `/etc/cloudflared/token` (root only) and in
  backups (`/var/backups/pop-in`, root only, not encrypted). Copy backups off the box encrypted.
