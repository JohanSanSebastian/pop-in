#!/usr/bin/env python3
"""pop-in web UI: a small management page for the box, standard library only.

Runs ON the server as your normal SSH user, on a Unix socket in a private
directory (~/.pop-in/ui.sock, mode 0700), so other users and containers on the
box can't reach it. From your computer:

    ssh -t -L 8090:/home/you/.pop-in/ui.sock you@your-server python3 /opt/pop-in/ui/server.py

Then open http://localhost:8090. Like mcp/server.py it only calls the pop-in
CLI through `sudo -n`, limited by mcp/sudoers.example. Destructive commands
(remove, restore) are deliberately not exposed: do those by hand.
"""
import hmac
import html
import json
import os
import re
import secrets
import socketserver
import subprocess
import sys
from http.server import BaseHTTPRequestHandler
from urllib.parse import parse_qs, quote, urlsplit

SOCK = os.path.expanduser("~/.pop-in/ui.sock")
HOSTNAMES = {"localhost", "127.0.0.1"}  # any local port: the user picks it in `ssh -L`
CSRF = secrets.token_urlsafe(32)
MAX_BODY = 16 * 1024
# fullmatch everywhere: `$` would let a trailing newline through. ASCII-only, and no leading "-".
NAME = re.compile(r"[a-z][a-z0-9-]{0,40}")
IMAGE = re.compile(r"[a-z0-9][\w.\-/:@]*", re.ASCII)
MEMORY = re.compile(r"[0-9]+[kmg]?")
URL = re.compile(r"https?://\S+")
ANSI = re.compile(r"\x1b\[[0-9;]*m")
HEADERS = {
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; "
                               "form-action 'self'; frame-ancestors 'none'",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "Cache-Control": "no-store",
}
CSS = """
body{margin:0;background:#1f1d18;color:#f5efe0;font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
main{max-width:960px;margin:0 auto;padding:24px 16px}
h1{color:#e8c547;margin:0 0 20px;font-size:28px}h2{font-size:17px;margin:0 0 12px}
section{background:#2a2721;border-radius:8px;padding:16px;margin-bottom:16px}
pre{font:13px/1.45 ui-monospace,Menlo,Consolas,monospace;white-space:pre-wrap;word-break:break-word;margin:0}
table{width:100%;border-collapse:collapse}th,td{text-align:left;padding:6px 8px;border-bottom:1px solid #3a362e}
th{color:#9a9384;font-weight:500}a{color:#e8c547}.muted{color:#9a9384}.err{color:#ff8a7a}
form{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:0}
input,select{background:#1f1d18;color:#f5efe0;border:1px solid #3a362e;border-radius:6px;padding:7px 9px;font:inherit;min-width:0;flex:1 1 140px}
button{background:#e8c547;color:#1f1d18;border:0;border-radius:6px;padding:8px 14px;font:inherit;font-weight:600;cursor:pointer}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px}.grid section{margin:0}
.row{display:flex;gap:8px;flex-wrap:wrap}.wide{overflow-x:auto}
"""
esc = html.escape


def popin(*args: str, timeout: int = 600) -> str:
    """Run `sudo -n pop-in <args>` and return combined, colour-stripped output."""
    try:
        proc = subprocess.run(["sudo", "-n", "/usr/local/bin/pop-in", *args],
                              capture_output=True, text=True, errors="replace", timeout=timeout)
    except subprocess.TimeoutExpired:
        return f"[timeout after {timeout}s]"
    out = ANSI.sub("", (proc.stdout + proc.stderr).strip())
    if proc.returncode != 0:
        return f"[exit {proc.returncode}]\n{out}"
    return out or "ok"


def check(ok: bool, msg: str) -> None:
    if not ok:
        raise ValueError(msg)


def do_action(f: dict) -> str:
    """Validate the posted form exactly like mcp/server.py, then call pop-in."""
    action = f.get("action", "")
    if action == "run":
        app, image, port, memory = (f.get(k, "") for k in ("app", "image", "port", "memory"))
        check(bool(NAME.fullmatch(app)), f"invalid app name: {app!r} (lowercase letters, digits, dashes)")
        check(bool(IMAGE.fullmatch(image)), f"invalid image: {image!r}")
        check(port.isascii() and port.isdigit() and 1 <= int(port) <= 65535, f"invalid port: {port!r}")
        check(not memory or bool(MEMORY.fullmatch(memory)), f"invalid memory: {memory!r}")
        return popin("run", app, image, str(int(port)), *([memory] if memory else []))
    if action == "add":
        module = f.get("module", "")
        check(bool(NAME.fullmatch(module)), f"invalid module: {module!r}")
        return popin("add", module)
    if action == "link":
        name, url = f.get("name", ""), f.get("url", "")
        check(bool(NAME.fullmatch(name)), f"invalid name: {name!r} (lowercase letters, digits, dashes)")
        check(bool(URL.fullmatch(url)), "url must start with http:// or https://")
        return popin("link", name, url)
    if action in ("doctor", "backup", "fix-proxy"):
        return popin(action)
    raise ValueError(f"unknown action: {action!r}")


def form(action: str, inner: str, button: str) -> str:
    return (f'<form method="post" action="/action"><input type="hidden" name="csrf" value="{esc(CSRF)}">'
            f'<input type="hidden" name="action" value="{esc(action)}">{inner}'
            f'<button type="submit">{esc(button)}</button></form>')


def apps_html() -> str:
    raw = popin("status", "--json")
    try:
        apps = json.loads(raw)
        rows = "".join(
            f"<tr><td>{esc(str(a.get('app', '')))}</td><td>{esc(str(a.get('running', '')))}</td>"
            f"<td>{esc(str(a.get('memory_used', '')))}</td>"
            f"<td><a href=\"{esc(str(a.get('url', '')))}\" rel=\"noreferrer\">{esc(str(a.get('url', '')))}</a></td>"
            f"<td><a href=\"/logs?app={esc(quote(str(a.get('app', ''))))}\">logs</a></td></tr>" for a in apps)
        return ('<div class="wide"><table><tr><th>App</th><th>Running</th><th>Memory</th><th>URL</th><th></th></tr>'
                f'{rows or "<tr><td colspan=5 class=muted>no apps yet</td></tr>"}</table></div>')
    except (ValueError, TypeError, AttributeError):
        return f"<pre>{esc(raw)}</pre>"


def modules_html() -> str:
    opts = []
    for line in popin("list").splitlines()[1:]:
        parts = line.split()
        if len(parts) >= 2 and NAME.fullmatch(parts[0]):
            mark = " (installed)" if parts[1] == "installed" else ""
            opts.append(f'<option value="{esc(parts[0])}">{esc(parts[0] + mark)}</option>')
    return f'<select name="module" aria-label="module">{"".join(opts)}</select>'


def page(title: str, body: str) -> bytes:
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8">'
            f'<meta name="viewport" content="width=device-width,initial-scale=1">'
            f'<title>{esc(title)}</title><style>{CSS}</style></head><body><main>'
            f'<h1>pop-in</h1>{body}</main></body></html>').encode()


def main_page(output: str = "", error: str = "") -> bytes:
    panel = ""
    if error:
        panel = f'<section><h2>Result</h2><pre class="err">error: {esc(error)}</pre></section>'
    elif output:
        panel = f"<section><h2>Result</h2><pre>{esc(output)}</pre></section>"
    field = lambda n, ph, req=True: (f'<input name="{n}" placeholder="{ph}" aria-label="{ph}"'
                                     f'{" required" if req else ""}>')
    return page("pop-in", panel
                + f"<section><h2>Apps</h2>{apps_html()}</section><div class=\"grid\">"
                + "<section><h2>Deploy an image</h2>" + form("run", field("app", "app name") + field("image", "image, e.g. nginx:1")
                                                              + field("port", "port") + field("memory", "memory, e.g. 256m", False), "Deploy") + "</section>"
                + "<section><h2>Add a module</h2>" + form("add", modules_html(), "Add") + "</section>"
                + "<section><h2>Add a dashboard link</h2>" + form("link", field("name", "name") + field("url", "https://..."), "Add link") + "</section>"
                + '<section><h2>Maintenance</h2><div class="row">' + form("doctor", "", "Doctor")
                + form("backup", "", "Backup now") + form("fix-proxy", "", "Fix proxy") + "</div></section></div>")


class Handler(BaseHTTPRequestHandler):
    timeout = 30  # a client that never finishes its request can't hold a thread forever

    def send(self, code: int, body: bytes) -> None:
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        for k, v in HEADERS.items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def deny(self, code: int, msg: str) -> None:
        self.send(code, page("pop-in", f'<section><pre class="err">{esc(msg)}</pre></section>'))

    def host_ok(self) -> bool:
        # DNS-rebinding protection: only answer to local host names (any port).
        if urlsplit("//" + self.headers.get("Host", "")).hostname not in HOSTNAMES:
            self.deny(403, "forbidden host")
            return False
        return True

    def do_GET(self) -> None:
        if not self.host_ok():
            return
        url = urlsplit(self.path)
        if url.path == "/":
            return self.send(200, main_page())
        if url.path == "/logs":
            q = {k: v[0] for k, v in parse_qs(url.query).items()}
            app = q.get("app", "")
            if not NAME.fullmatch(app):
                return self.send(400, main_page(error=f"invalid app name: {app!r}"))
            try:
                lines = max(1, min(int(q.get("lines", "100")), 1000))
            except ValueError:
                lines = 100
            out = popin("logs", app, str(lines), timeout=60)
            return self.send(200, page(f"logs: {app}", f'<p><a href="/">&larr; back</a></p>'
                                       f"<section><h2>Logs: {esc(app)} (last {lines})</h2><pre>{esc(out)}</pre></section>"))
        self.deny(404, "not found")

    def do_POST(self) -> None:
        if not self.host_ok():
            return
        if urlsplit(self.path).path != "/action":
            return self.deny(404, "not found")
        origin = self.headers.get("Origin")
        if origin is not None and (not origin.startswith("http://") or urlsplit(origin).hostname not in HOSTNAMES):
            return self.deny(403, "forbidden origin")
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return self.deny(400, "bad content-length")
        if length < 0 or length > MAX_BODY:
            self.close_connection = True
            return self.deny(413, "request too large")
        raw = self.rfile.read(length).decode("utf-8", "replace")
        f = {k: v[0].strip() for k, v in parse_qs(raw, keep_blank_values=True).items()}
        if not hmac.compare_digest(f.get("csrf", "").encode(), CSRF.encode()):
            return self.deny(403, "missing or invalid csrf token")
        try:
            self.send(200, main_page(output=do_action(f)))
        except ValueError as e:
            self.send(400, main_page(error=str(e)))

    def log_message(self, fmt: str, *args) -> None:
        # Request line only (method + path); the CSRF token travels in POST bodies, never logged.
        sys.stderr.write(f"{args[0] if args else ''}\n")


class Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


if __name__ == "__main__":
    # Unix socket in a 0700 dir: unlike 127.0.0.1, other local users/containers can't connect.
    os.umask(0o077)
    os.makedirs(os.path.dirname(SOCK), exist_ok=True)
    os.chmod(os.path.dirname(SOCK), 0o700)
    if os.path.exists(SOCK):
        os.unlink(SOCK)  # stale socket from a previous run
    server = Server(SOCK, Handler)
    print(f"pop-in UI listening on {SOCK}\nOpen http://localhost:8090 (Ctrl-C to stop)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        os.unlink(SOCK)
