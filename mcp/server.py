#!/usr/bin/env python3
"""lemonpepper MCP server — manage the box from Claude (or any MCP client).

Runs ON the server over stdio, so the client just SSHes in:

    {
      "mcpServers": {
        "lemonpepper": {
          "command": "ssh",
          "args": ["you@your-server", "python3", "/opt/lemonpepper/mcp/server.py"]
        }
      }
    }

It only calls the `lemonpepper` CLI through `sudo -n`, limited by
mcp/sudoers.example. Destructive commands (remove, restore) are
deliberately not exposed: do those by hand.
"""
import re
import subprocess

from mcp.server.fastmcp import FastMCP

mcp = FastMCP("lemonpepper")
NAME = re.compile(r"^[a-z][a-z0-9-]{0,40}$")
ANSI = re.compile(r"\x1b\[[0-9;]*m")


def lp(*args: str, timeout: int = 600) -> str:
    """Run `sudo -n lemonpepper <args>` and return combined, colour-stripped output."""
    proc = subprocess.run(
        ["sudo", "-n", "/usr/local/bin/lemonpepper", *args],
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
    return lp("status", "--json")


@mcp.tool()
def doctor() -> str:
    """Health check: Dokku, Cloudflare Tunnel, Docker, disk, RAM, swap, last backup,
    and reboot safety (tunnel token file, stale nginx config, fsck auto-repair)."""
    return lp("doctor")


@mcp.tool()
def list_modules() -> str:
    """Show available lemonpepper modules and which are installed."""
    return lp("list")


@mcp.tool()
def add_module(module: str) -> str:
    """Install a lemonpepper module, e.g. 'homepage' or 'monitor'."""
    check_name(module, "module")
    return lp("add", module)


@mcp.tool()
def run_app(app: str, image: str, port: int, memory: str = "") -> str:
    """Deploy any Docker image as <app>.<domain>.

    port: the port the container listens on. memory: optional cap like '256m'.
    """
    check_name(app, "app name")
    if not re.match(r"^[\w.\-/:@]+$", image):
        raise ValueError(f"invalid image: {image!r}")
    if memory and not re.match(r"^\d+[kmg]?$", memory):
        raise ValueError(f"invalid memory: {memory!r}")
    args = ["run", app, image, str(int(port))] + ([memory] if memory else [])
    return lp(*args)


@mcp.tool()
def logs(app: str, lines: int = 100) -> str:
    """Recent logs for an app."""
    check_name(app, "app name")
    return lp("logs", app, str(max(1, min(int(lines), 1000))), timeout=60)


@mcp.tool()
def link(name: str, url: str) -> str:
    """Add a dashboard tile for something that isn't a Dokku app."""
    check_name(name, "name")
    if not re.match(r"^https?://[^\s]+$", url):
        raise ValueError("url must start with http:// or https://")
    return lp("link", name, url)


@mcp.tool()
def backup() -> str:
    """Take a backup right now."""
    return lp("backup")


@mcp.tool()
def fix_proxy() -> str:
    """Rebuild Dokku's nginx config for all apps. Use when apps return 502 after a
    reboot or power cut (nginx still points at old container IPs)."""
    return lp("fix-proxy")


if __name__ == "__main__":
    mcp.run()
