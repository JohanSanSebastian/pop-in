# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Stack

Showcase page: delegated. Chosen: one static HTML/CSS page in `site/`, no build step and no dependencies,
published with GitHub Pages. It matches a project that is a few bash scripts and a small Python file.
The product itself is bash (CLI, installer, modules) plus standard-library Python (`mcp/server.py`,
`ui/server.py`).

## Users

People with an old laptop or PC (8 GB RAM, a spinning hard drive is fine) who want to self-host apps
but **can't or don't want to open ports**: CGNAT, hostel or university Wi-Fi, a router they don't
control. They set the box up once, then leave it and manage it remotely while they're somewhere else:
from the CLI over SSH, a small web UI through an SSH forward, or by talking to Claude over MCP.

## Product Purpose

pop-in turns an old laptop into a home cloud with no port forwarding. It is an opinionated layer on
top of Dokku: Dokku runs the apps, and pop-in handles everything around them. That covers a Cloudflare
Tunnel wildcard (every app gets `https://<app>.your-domain` automatically), a dashboard that fills
itself in, nightly backups, tuning for weak hardware, recovery after a power cut, and remote management.
Success means the box keeps serving apps on its own, through reboots and power cuts, with nobody at it.

## Positioning

- No open ports: cloudflared makes an outbound connection, so it works behind CGNAT and on networks
  the user can't configure. The home IP is never published.
- Built for neglected hardware and unattended operation: swap, log caps and lid-close handling, plus
  automatic recovery after a power loss (nginx rebuild, `fsck.repair=yes`).
- Every app stays a normal Dokku app. Uninstalling pop-in leaves the apps running.
- Small and readable: bash scripts you can read in one sitting, not a platform with its own UI stack.
  Coolify, Dokploy and CapRover offer web dashboards; pop-in stays scripts plus a CLI, MCP and a
  minimal UI.

## Operating Context

- Install: clone the repo, copy `pop-in.conf.example` to `/etc/pop-in/pop-in.conf`, set `DOMAIN` and
  `CF_TUNNEL_TOKEN`, run `sudo ./install.sh`. A one-time Cloudflare setup comes first (`docs/cloudflare.md`).
- Daily use: `pop-in status | add | run | link | logs | backup | doctor | fix-proxy`.
- Remote: MCP server over SSH (`mcp/server.py`), web UI over an SSH forward to a Unix socket (`ui/server.py`).
- Needs Ubuntu 22.04/24.04 or Debian (Pop!_OS works) and a domain on Cloudflare.

## Capabilities and Constraints

- Modules: `homepage` (dashboard), `monitor` (Glances), `n8n`, `minecraft` (Paper, optional playit.gg).
- `pop-in run <app> <image> <port> [mem]` deploys any Docker image at `<app>.your-domain`.
- Everything under `*.your-domain` is public unless the user adds Cloudflare Access.
- Limitations: one box (no multi-node), backups stay unencrypted on the same disk, `restore` only
  redeploys image-based apps, raw TCP needs playit.gg or the LAN.
- Destructive actions (remove, restore) are deliberately kept off the MCP server and the web UI.

## Brand Commitments

- Name: **pop-in**, lowercase, with a hyphen. The repository is named `lemonpepper`; the product is pop-in.
- Voice: plain, direct, short sentences, no marketing fluff (see README.md and docs/).
- License: MIT. Built on Dokku (MIT); cloudflared is Apache-2.0 (see NOTICE).
- Existing asset: `.github/assets/banner.svg`.

## Evidence on Hand

Use only what's in the repo: the README, the docs, real CLI commands and their output formats, the
architecture diagram, the module list, the banner, and the web UI (`ui/server.py`), which can be
rendered with sample data. There are **no** testimonials, user counts, benchmarks, press, or real
screenshots of a running box, and none should be made up.

## Product Principles

1. Works with nobody at the box: every feature must survive reboots and power cuts unattended.
2. No open ports, ever. Reachability comes from the outbound tunnel, management from SSH.
3. Small enough to read: prefer a few lines of bash over a new component or dependency.
4. Never trap the user: apps stay plain Dokku apps, config stays plain files.
5. Safe by default and honest about what's public and what still needs protecting.
