# After a power cut

lemonpepper is meant to be left alone, so a sudden power loss must not need anyone at the box.
`install.sh` (step 6, `resilience/boot.sh`) sets this up. Here is what breaks and what handles it.

| Symptom | Cause | Handled by |
|---|---|---|
| Box stays off after power returns | BIOS default | **You:** BIOS → *AC Power Recovery* → On |
| Box never finishes booting (no monitor, so you can't see why) | Filesystem check waiting at a prompt | `fsck.repair=yes` on the kernel command line |
| `ssh you@box` → *Could not resolve hostname* | Router rebooted, name/IP changed | **You:** DHCP reservation in the router; or Tailscale |
| Every site down, `cloudflared` stuck in `activating` | Service points at `/etc/cloudflared/token` but the file doesn't exist (the tunnel had been started by hand) | `tunnel/setup.sh` always writes the token file; `doctor` checks it |
| Tunnel up but Dokku apps **502**, nginx log says `connection refused` to `172.17.0.x` | Docker gave containers new IPs; Dokku's nginx config still has the old ones | `lemonpepper-proxy-fix.service` rebuilds it `BOOT_PROXY_DELAY` s after boot |
| A `docker run` container (e.g. a game server) stays down | No restart policy | `resilience/boot.sh` warns; `docker update --restart unless-stopped <name>` |

Dokku apps take about **boot time + `BOOT_PROXY_DELAY` (180 s)** to come back. The delay has to
outlast `dokku-redeploy`, which restarts the apps (and changes their IPs again). 60 s was too
short on a hard drive.

## Checking by hand

```bash
sudo lemonpepper doctor          # flags all of the above
sudo lemonpepper fix-proxy       # apps 502? rebuild nginx config now
systemctl status lemonpepper-proxy-fix --no-pager   # "activating (start-pre)" = still waiting
sudo journalctl -u cloudflared -n 30 --no-pager
```

## Test it before you leave

`sudo reboot`, wait ~5 minutes, then check that `https://homepage.your-domain` loads and
`sudo lemonpepper doctor` is all green, without touching the box.

A small UPS is still the best fix: it avoids the unclean shutdown entirely and protects the
hard drive and any game-world files.
