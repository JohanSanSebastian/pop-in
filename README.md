# pop-in

**Turn an old laptop into a home cloud with no port forwarding.**

pop-in is an opinionated layer on top of [Dokku](https://dokku.com). Dokku runs your apps.
pop-in handles everything around them: a Cloudflare Tunnel wildcard so every app gets
`https://<app>.your-domain` automatically, a dashboard that fills itself in, nightly backups,
tuning for weak hardware, and an MCP server so you can run the box by talking to Claude.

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
   │  pop-in: modules · dashboard · backups │
   │             · low-spec tuning · MCP       │
   └───────────────────────────────────────────┘
```

## Who it's for

- You have an old machine (8 GB RAM, a spinning hard drive is fine).
- You **can't** or don't want to open ports: CGNAT, hostel/uni Wi-Fi, a router you don't control.
- You want to manage it remotely, including from Claude, while you're somewhere else.

## Install

Needs Ubuntu 22.04/24.04 or Debian (Pop!_OS works), and a domain on Cloudflare.

```bash
git clone https://github.com/<you>/pop-in && cd pop-in
sudo mkdir -p /etc/pop-in
sudo cp pop-in.conf.example /etc/pop-in/pop-in.conf
sudo nano /etc/pop-in/pop-in.conf      # DOMAIN + CF_TUNNEL_TOKEN
sudo ./install.sh
```

First do the one-time Cloudflare setup in [docs/cloudflare.md](docs/cloudflare.md).
The install script can be re-run safely.

## Use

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

Regular Dokku keeps working too: `git push dokku main` still deploys, and `pop-in sync`
puts the app on the dashboard.

## Modules

| Module     | URL                    | What                                    |
|------------|------------------------|-----------------------------------------|
| `homepage` | `homepage.your-domain` | [Homepage](https://gethomepage.dev) dashboard, tiles generated from your apps |
| `monitor`  | `monitor.your-domain`  | Live CPU/RAM/disk/container usage (Glances) |
| `n8n`      | `n8n.your-domain`      | [n8n](https://n8n.io) workflow automation; encryption key kept across re-installs |
| `minecraft`| `<box-ip>:25565`, or a playit.gg address | Paper server (any type/version), optional [playit.gg](https://playit.gg) tunnel, world in nightly backups |

Both are one command, with settings in `/etc/pop-in/pop-in.conf` (all optional):

```bash
sudo pop-in add n8n          # then open https://n8n.your-domain and create the owner account
sudo pop-in add minecraft    # 2G Paper server on :25565
```

Minecraft needs raw TCP, which the Cloudflare Tunnel doesn't carry, so it runs as a plain
Docker container. For friends outside your Wi-Fi, put a playit.gg agent key in `PLAYIT_SECRET_KEY`
and re-run `pop-in add minecraft`; pop-in starts the agent for you.
Change version, RAM or online mode in the config, then re-run the same command: the world is kept.

Write your own module by copying [`modules/_template`](modules/_template/module.sh). It's one bash
file with `module_install` and `module_remove`.

## Manage it from Claude (MCP)

On the server: `sudo pip install --break-system-packages -r mcp/requirements.txt`, then install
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
Destructive actions (remove, restore) are left out on purpose.

## What pop-in changes on your system

- Installs Dokku and cloudflared (from their official sources)
- Adds a swapfile if you have none, sets `vm.swappiness=10`, caps journald at 200 MB
- Sets Docker log rotation **only if** `/etc/docker/daemon.json` doesn't exist
- Stops laptop lid-close from suspending
- Stores the tunnel token in `/etc/cloudflared/token` (root only) and runs cloudflared from it on boot
- Power-loss recovery: a boot service that rebuilds Dokku's nginx config once apps have restarted,
  and `fsck.repair=yes` so a disk check never waits at a prompt. See [docs/power-loss.md](docs/power-loss.md)
- Nightly cron backup to `/var/backups/pop-in` (keeps 7)

## pop-in vs Dokku

Dokku is the engine and pop-in is a packaged setup that uses it. Every pop-in app is a
normal Dokku app. If you uninstall pop-in, your apps keep running.

## License

MIT. Built on [Dokku](https://github.com/dokku/dokku) (MIT). See [NOTICE](NOTICE).
