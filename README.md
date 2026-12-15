<div align="center">

<img src=".github/assets/banner.svg" alt="pop-in: turn an old laptop into a home cloud" width="100%">

<h1>pop-in</h1>

<p><b>Turn an old laptop into a home cloud, with no port forwarding.</b></p>

[![Dokku](https://img.shields.io/badge/built_on-Dokku-e8c547?style=for-the-badge&labelColor=1f1d18)](https://dokku.com)
[![Cloudflare Tunnel](https://img.shields.io/badge/Cloudflare_Tunnel-F38020?style=for-the-badge&logo=cloudflare&logoColor=white)](docs/cloudflare.md)
[![MCP](https://img.shields.io/badge/MCP-ready-1f1d18?style=for-the-badge&logo=anthropic&logoColor=e8c547)](#works-with-your-agent)
[![License](https://img.shields.io/badge/license-MIT-e8c547?style=for-the-badge&labelColor=1f1d18)](LICENSE)

[Setup guide](docs/setup.md) · [Install](#installation) · [Usage](#usage) · [Modules](#modules) · [Agent](#works-with-your-agent) · [Web UI](#web-ui) · [Limitations](#limitations) · [Power cuts](docs/power-loss.md)

</div>

<br>

<table>
  <tr>
    <td width="33%" valign="top"><b>No open ports</b><br>A Cloudflare Tunnel wildcard gives every app <code>https://&lt;app&gt;.your-domain</code>, even behind CGNAT.</td>
    <td width="33%" valign="top"><b>Survives power cuts</b><br>Comes back on its own: tunnel, nginx and apps, with no one at the box.</td>
    <td width="33%" valign="top"><b>Run it from Claude</b><br>An MCP server over SSH for status, deploys, logs and backups.</td>
  </tr>
</table>

pop-in is an opinionated layer on top of [Dokku](https://dokku.com). Dokku runs your apps. pop-in
handles everything around them: a Cloudflare Tunnel wildcard so every app gets `https://<app>.your-domain`
automatically, a dashboard that fills itself in, nightly backups, tuning for weak hardware, and an MCP
server so you can run the box by talking to Claude.

It is made for an old machine (8 GB of RAM and a spinning hard drive are fine) on a network where you
**can't** or don't want to open ports: CGNAT, hostel or university Wi-Fi, a router you don't control.
You manage it remotely, from the CLI or from Claude, while you are somewhere else.

```
            Internet
               │  https://anything.your-domain
        ┌──────▼──────┐
        │  Cloudflare │  TLS, DNS, optional Access login
        └──────▲──────┘
               │  outbound tunnel (no open ports, works behind CGNAT)
   ┌───────────┴───────────────────────────────┐
   │  your old laptop                          │
   │  cloudflared → Dokku nginx :80 → apps     │
   │  pop-in: modules · dashboard · backups    │
   │          · low-spec tuning · MCP          │
   └───────────────────────────────────────────┘
```

## Installation

**New to this? Follow the [setup guide](docs/setup.md).** It goes from a blank laptop to a working,
locked-down box, step by step.

For the commands alone: first do the one-time [Cloudflare setup](docs/cloudflare.md). It takes about
five minutes, and you never touch Cloudflare again when you add apps.

You need Ubuntu 22.04/24.04 or Debian (Pop!_OS works) and a domain on Cloudflare.

```bash
git clone https://github.com/JohanSanSebastian/lemonpepper.git pop-in && cd pop-in
sudo mkdir -p /etc/pop-in
sudo cp pop-in.conf.example /etc/pop-in/pop-in.conf
sudo nano /etc/pop-in/pop-in.conf      # DOMAIN + CF_TUNNEL_TOKEN
sudo ./install.sh
```

The install script can be re-run safely: every step checks before it changes anything.

> [!IMPORTANT]
> Everything under `*.your-domain` is **public** unless you protect it. Put admin pages (the dashboard,
> `monitor`, `n8n`) behind a [Cloudflare Access](docs/cloudflare.md#protecting-private-apps) policy.
> nginx listens on loopback only, so nobody on your LAN can get around Access.

> [!TIP]
> Before you leave the box alone, test a power cut: `sudo reboot`, wait about five minutes, then check
> that `sudo pop-in doctor` is all green. [After a power cut](docs/power-loss.md) explains what can break.

## Usage

```bash
pop-in status                         # apps, memory, URLs
pop-in add monitor                    # install a module
pop-in run uptime louislam/uptime-kuma:1 3001 256m
                                      # any Docker image -> uptime.your-domain
pop-in link mcpanel https://mcpanel.your-domain
                                      # dashboard tile for something outside Dokku
pop-in doctor                         # health check (incl. reboot safety)
pop-in fix-proxy                      # apps 502 after a reboot? rebuild nginx config
pop-in backup / restore <file>
```

Regular Dokku keeps working too: `git push dokku main` still deploys, and `pop-in sync` puts the app on
the dashboard.

## How pop-in compares

Dokku is the engine and pop-in is a packaged setup that uses it. Every pop-in app is a normal Dokku app,
so if you uninstall pop-in, your apps keep running. What pop-in adds is the part Dokku leaves to you on a
home machine: getting traffic in without open ports, surviving a power cut with nobody at the box,
backups, and a dashboard. Coolify, Dokploy and CapRover give you a web UI to run containers; pop-in stays
a small set of bash scripts you can read in one sitting.

## Works with your agent

Connect Claude (or any MCP client) and it can check health, install modules, deploy images, read logs,
add dashboard tiles, take backups and fix the proxy. Destructive actions (remove, restore) are left out
on purpose.

On the server, run `sudo pip install --break-system-packages -r mcp/requirements.txt`, then install
[`mcp/sudoers.example`](mcp/sudoers.example). In your MCP client:

```json
{
  "mcpServers": {
    "pop-in": {
      "command": "ssh",
      "args": ["you@your-server", "python3", "/opt/pop-in/mcp/server.py"]
    }
  }
}
```

Tools: `status`, `doctor`, `list_modules`, `add_module`, `run_app`, `logs`, `link`, `backup`, `fix_proxy`.

## Web UI

A small web page with the same actions as the MCP server: app status and logs, deploys, modules,
dashboard links, doctor, backups and fix-proxy. It listens on a private Unix socket (`~/.pop-in/ui.sock`),
is never published through the tunnel, and you reach it through SSH. One command on your computer
starts it and forwards it (replace `/home/you` with your home directory on the server):

```bash
ssh -t -L 8090:/home/you/.pop-in/ui.sock you@your-server python3 /opt/pop-in/ui/server.py
```

Then open http://localhost:8090. Ctrl-C stops it. It needs the sudoers file from the
[agent section](#works-with-your-agent), but not the pip install.

## Modules

| Module      | URL                                      | What                                                                 |
|-------------|------------------------------------------|----------------------------------------------------------------------|
| `homepage`  | `homepage.your-domain`                   | [Homepage](https://gethomepage.dev) dashboard, tiles generated from your apps |
| `monitor`   | `monitor.your-domain`                    | Live CPU/RAM/disk/container usage (Glances)                          |
| `n8n`       | `n8n.your-domain`                        | [n8n](https://n8n.io) workflow automation; encryption key kept across re-installs |
| `minecraft` | `<box-ip>:25565`, or a playit.gg address | Paper server (any type/version), optional [playit.gg](https://playit.gg) tunnel, world in nightly backups |

Each one is a single command, with settings in `/etc/pop-in/pop-in.conf` (all optional):

```bash
sudo pop-in add n8n          # then open https://n8n.your-domain and create the owner account
sudo pop-in add minecraft    # 2G Paper server on :25565
```

Minecraft needs raw TCP, which the Cloudflare Tunnel doesn't carry, so it runs as a plain Docker
container. For friends outside your Wi-Fi, put a playit.gg agent key in `PLAYIT_SECRET_KEY` and re-run
`pop-in add minecraft`; pop-in starts the agent for you. Change version, RAM or online mode in the config,
then re-run the same command: the world is kept.

Write your own module by copying [`modules/_template`](modules/_template/module.sh). It's one bash file
with `module_install` and `module_remove`.

## What pop-in changes on your system

<details>
<summary>Everything the installer touches (click to expand)</summary>

<br>

- Installs Dokku and cloudflared (from their official sources)
- Adds a swapfile if you have none, sets `vm.swappiness=10`, caps journald at 200 MB
- Sets Docker log rotation **only if** `/etc/docker/daemon.json` doesn't exist
- Stops laptop lid-close from suspending
- Stores the tunnel token in `/etc/cloudflared/token` (root only) and runs cloudflared from it on boot
- Power-loss recovery: a boot service that rebuilds Dokku's nginx config once apps have restarted, and
  `fsck.repair=yes` so a disk check never waits at a prompt. See [docs/power-loss.md](docs/power-loss.md)
- Nightly cron backup to `/var/backups/pop-in` (keeps 7)
- nginx listens on loopback only, so the LAN can't bypass Cloudflare Access

</details>

## Limitations

- One box. There is no multi-node setup.
- Backups stay on the same disk and are not encrypted. Copy them somewhere else yourself.
- `restore` only redeploys apps that were deployed from an image. Git-pushed apps have to be pushed again.
- Apps are only reachable over HTTP(S) through the tunnel. Raw TCP (like Minecraft) needs playit.gg or
  your LAN.

## Contributing

Issues and pull requests are welcome. The easiest way in is a new module: copy
[`modules/_template`](modules/_template/module.sh) and open a PR. [CONTRIBUTING.md](CONTRIBUTING.md)
covers testing and commit style, and [CHANGELOG.md](CHANGELOG.md) lists what changed. Report security
issues privately, as [SECURITY.md](SECURITY.md) describes.

## Help

Start with `sudo pop-in doctor`, then the [setup guide](docs/setup.md), [After a power cut](docs/power-loss.md)
and [Cloudflare setup](docs/cloudflare.md). For a bug or a question the docs don't answer,
[open an issue](https://github.com/JohanSanSebastian/lemonpepper/issues).

## License

MIT. Built on [Dokku](https://github.com/dokku/dokku) (MIT). See [NOTICE](NOTICE).

---

<div align="center"><sub>Made for old laptops that deserve a second life.</sub></div>
