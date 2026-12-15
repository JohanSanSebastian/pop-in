# Cloudflare setup (one time, ~5 minutes)

lemonpepper uses one wildcard route, so you never touch Cloudflare again when you add apps.

1. **Add your domain to Cloudflare** (nameservers pointed at Cloudflare).
2. **Create a tunnel:** Zero Trust → Networks → Tunnels → Create → *Cloudflared*.
   Copy the token from the install command and put it in `CF_TUNNEL_TOKEN`.
3. **Add a public hostname** on that tunnel:
   - Subdomain: `*`  · Domain: `your-domain`
   - Service: `HTTP` → `localhost:80`
4. **DNS:** the dashboard doesn't always create a wildcard record. If `*.your-domain`
   is missing, add a `CNAME` named `*` pointing to `<tunnel-id>.cfargotunnel.com`, proxied (orange cloud).

`tunnel/setup.sh` probes a random subdomain afterwards. A 404 from nginx means the wildcard works.

## Protecting private apps

Anything under `*.your-domain` is public. For admin pages (monitor, dashboards),
add a Cloudflare Access application (Zero Trust → Access → Applications → Self-hosted)
for `monitor.your-domain` with an email-OTP policy containing only your address.

## Why no port forwarding

cloudflared makes an outbound connection to Cloudflare, so the box works behind
CGNAT, hostel/university Wi-Fi, or a router you can't configure. Your home IP is
never published.
