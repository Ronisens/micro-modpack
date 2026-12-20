#!/usr/bin/env python3
"""Post Minecraft server status changes to a Discord webhook.

Run every minute from cron on the Micro:
    * * * * * /usr/bin/python3 /opt/micro-modpack/server/mc-status.py

Each run asks the server who is online (rcon-cli "list" inside the mc
container) and compares with the last run. It only posts when something
changed: server starting / online / offline, or a player joining or
leaving. Nothing stays running between checks.

Needs DISCORD_WEBHOOK_URL in server/.env (never commit that file).
Optional DISCORD_LOG_WEBHOOK_URL sends joins/leaves to a separate channel.
Standard library only.
"""
import json
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
ENV_FILE = HERE / ".env"
STATE_FILE = HERE / ".mc-status.state"
CONTAINER = "mc"

COLORS = {"online": 0x2ECC71, "starting": 0xF1C40F, "offline": 0xE74C3C, "players": 0x3498DB}


def load_env() -> dict:
    env = {}
    if ENV_FILE.exists():
        for line in ENV_FILE.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                env[key.strip()] = value.strip().strip('"').strip("'")
    return env


def run(*cmd: str) -> tuple[int, str]:
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
        return p.returncode, p.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""


def current_status() -> dict:
    """{"state": online|starting|offline, "players": [...], "max": n}"""
    code, running = run("docker", "inspect", "-f", "{{.State.Running}}", CONTAINER)
    if code != 0 or running != "true":
        return {"state": "offline", "players": [], "max": 0}
    code, out = run("docker", "exec", CONTAINER, "rcon-cli", "list")
    # rcon-cli adds terminal color codes (e.g. a trailing "\x1b[0m"), and the
    # server may send Minecraft "§" codes; strip both so they aren't read as
    # player names.
    out = re.sub(r"\x1b\[[0-9;]*m|§.", "", out)
    # "There are 2 of a max of 20 players online: Alex, Steve"
    m = re.search(r"There are (\d+) of a max of (\d+) players online:?\s*(.*)", out)
    if code != 0 or not m:
        return {"state": "starting", "players": [], "max": 0}
    names = [n.strip() for n in m.group(3).split(",") if n.strip()]
    return {"state": "online", "players": sorted(names), "max": int(m.group(2))}


def describe(old: dict, new: dict) -> list[tuple[str, int]]:
    """Messages (text, color) for what changed between two checks."""
    msgs = []
    if new["state"] != old["state"]:
        if new["state"] == "online":
            msgs.append((f"🟢 **Server online** ({len(new['players'])}/{new['max']} players)", COLORS["online"]))
        elif new["state"] == "starting":
            msgs.append(("🟡 **Server starting...**", COLORS["starting"]))
        else:
            msgs.append(("🔴 **Server offline**", COLORS["offline"]))
    if new["state"] == "online" and old["state"] == "online":
        joined = sorted(set(new["players"]) - set(old["players"]))
        left = sorted(set(old["players"]) - set(new["players"]))
        count = f"({len(new['players'])}/{new['max']} online)"
        for name in joined:
            msgs.append((f"➕ **{name}** joined {count}", COLORS["players"]))
        for name in left:
            msgs.append((f"➖ **{name}** left {count}", COLORS["players"]))
    return msgs


def post(webhook: str, msgs: list[tuple[str, int]]) -> bool:
    body = json.dumps({
        "username": "Micro Server",
        "embeds": [{"description": text, "color": color} for text, color in msgs[:10]],
    }).encode()
    req = urllib.request.Request(webhook, data=body, method="POST", headers={
        "Content-Type": "application/json",
        "User-Agent": "micro-modpack-status (cron, 1.0)",  # Discord rejects some default agents
    })
    try:
        with urllib.request.urlopen(req, timeout=15):
            return True
    except Exception as e:  # network down etc.: try again next minute
        print(f"Discord post failed: {e}", file=sys.stderr)
        return False


def main() -> None:
    env = load_env()
    webhook = env.get("DISCORD_WEBHOOK_URL", "")
    log_webhook = env.get("DISCORD_LOG_WEBHOOK_URL", "") or webhook
    new = current_status()
    try:
        old = json.loads(STATE_FILE.read_text())
    except (OSError, ValueError):
        STATE_FILE.write_text(json.dumps(new))  # first run: remember, don't post
        return
    msgs = describe(old, new)
    if not msgs:
        return
    if "--dry-run" in sys.argv:  # show what would be posted, change nothing
        print("\n".join(text for text, _ in msgs))
        return
    if not webhook:
        print("No DISCORD_WEBHOOK_URL in .env; would have posted:\n" + "\n".join(t for t, _ in msgs))
        ok = True
    else:
        # Status (online/offline/starting) to the main channel; joins and
        # leaves to the logs channel when DISCORD_LOG_WEBHOOK_URL is set.
        status = [m for m in msgs if m[1] != COLORS["players"]]
        players = [m for m in msgs if m[1] == COLORS["players"]]
        ok = True
        if status:
            ok = post(webhook, status) and ok
        if players:
            ok = post(log_webhook, players) and ok
    if ok:  # only remember the new state once Discord has it
        STATE_FILE.write_text(json.dumps(new))


if __name__ == "__main__":
    main()
