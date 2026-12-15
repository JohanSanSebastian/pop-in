#!/usr/bin/env python3
"""pop-in MCP server — manage the box from Claude (or any MCP client).

Runs ON the server over stdio, so the client just SSHes in:

    {
      "mcpServers": {
        "pop-in": {
          "command": "ssh",
          "args": ["you@your-server", "python3", "/opt/pop-in/mcp/server.py"]
        }
      }
    }

It only calls the `pop-in` CLI through `sudo -n`, limited by
mcp/sudoers.example. Destructive commands (remove, restore) are
deliberately not exposed: do those by hand.
"""
import re
import subprocess

from mcp.server.fastmcp import FastMCP

mcp = FastMCP("pop-in")
NAME = re.compile(r"^[a-z][a-z0-9-]{0,40}\Z")
ANSI = re.compile(r"\x1b\[[0-9;]*m")


def popin(*args: str, timeout: int = 600) -> str:
    """Run `sudo -n pop-in <args>` and return combined, colour-stripped output."""
    proc = subprocess.run(
        ["sudo", "-n", "/usr/local/bin/pop-in", *args],
        capture_output=True, text=True, timeout=timeout,
    )
    out = ANSI.sub("", (proc.stdout + proc.stderr).strip())
    if proc.returncode != 0:
        return f"[exit {proc.returncode}]\n{out}"
    return out or "ok"


def check_name(value: str, what: str) -> None:
    if not NAME.match(value):
        raise ValueError(f"invalid {what}: {value!r} (lowercase letters, digits, dashes)")


@mcp.tool()
def status() -> str:
    """List every app with running state, memory used and public URL (JSON)."""
    return popin("status", "--json")


@mcp.tool()
def doctor() -> str:
    """Health check: Dokku, Cloudflare Tunnel, Docker, disk, RAM, swap, last backup,
    and reboot safety (tunnel token file, stale nginx config, fsck auto-repair)."""
    return popin("doctor")


@mcp.tool()
def list_modules() -> str:
    """Show available pop-in modules and which are installed."""
    return popin("list")


@mcp.tool()
def add_module(module: str) -> str:
    """Install a pop-in module, e.g. 'homepage' or 'monitor'."""
    check_name(module, "module")
    return popin("add", module)


@mcp.tool()
def run_app(app: str, image: str, port: int, memory: str = "") -> str:
    """Deploy any Docker image as <app>.<domain>.

    port: the port the container listens on. memory: optional cap like '256m'.
    """
    check_name(app, "app name")
    if not re.match(r"^[a-z0-9][\w.\-/:@]*\Z", image, re.ASCII):
        raise ValueError(f"invalid image: {image!r}")
    if memory and not re.match(r"^[0-9]+[kmg]?\Z", memory):
        raise ValueError(f"invalid memory: {memory!r}")
    args = ["run", app, image, str(int(port))] + ([memory] if memory else [])
    return popin(*args)


@mcp.tool()
def logs(app: str, lines: int = 100) -> str:
    """Recent logs for an app."""
    check_name(app, "app name")
    return popin("logs", app, str(max(1, min(int(lines), 1000))), timeout=60)


@mcp.tool()
def link(name: str, url: str) -> str:
    """Add a dashboard tile for something that isn't a Dokku app."""
    check_name(name, "name")
    if not re.match(r"^https?://\S+\Z", url):
        raise ValueError("url must start with http:// or https://")
    return popin("link", name, url)


@mcp.tool()
def backup() -> str:
    """Take a backup right now."""
    return popin("backup")


@mcp.tool()
def fix_proxy() -> str:
    """Rebuild Dokku's nginx config for all apps. Use when apps return 502 after a
    reboot or power cut (nginx still points at old container IPs)."""
    return popin("fix-proxy")


if __name__ == "__main__":
    mcp.run()
