#!/usr/bin/env python3
"""Status line: default session context plus weekly allowance remaining."""

import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

HOME = Path(os.environ.get("GROK_HOME") or Path.home() / ".grok")
CACHE = HOME / "statusline-weekly.json"
AUTH = HOME / "auth.json"
BILLING_URL = "https://cli-chat-proxy.grok.com/v1/billing?format=credits"
CACHE_TTL_SECS = 120

RESET = "\033[0m"
AMBER = "\033[33m"
GREEN = "\033[32m"
RED = "\033[31m"


def load_stdin():
    raw = sys.stdin.read()
    if not raw.strip():
        return {}
    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        return {}
    return data if isinstance(data, dict) else {}


def basename(payload):
    workspace = payload.get("workspace") if isinstance(payload.get("workspace"), dict) else {}
    path = workspace.get("current_dir") or payload.get("cwd") or ""
    if not isinstance(path, str) or not path:
        return "?"
    name = path.rstrip("/").rsplit("/", 1)[-1]
    return name or "?"


def model_name(payload):
    model = payload.get("model") if isinstance(payload.get("model"), dict) else {}
    name = model.get("display_name")
    return name if isinstance(name, str) and name else "?"


def context_label(payload):
    window = payload.get("context_window") if isinstance(payload.get("context_window"), dict) else {}
    pct = window.get("used_percentage")
    if not isinstance(pct, (int, float)):
        return None
    text = f"{int(pct)}% ctx"
    if pct >= 80:
        return f"{AMBER}{text}{RESET}"
    return text


def read_token():
    try:
        auth = json.loads(AUTH.read_text())
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(auth, dict):
        return None
    for value in auth.values():
        if isinstance(value, dict) and isinstance(value.get("key"), str) and value["key"]:
            return value["key"]
    return None


def read_cache():
    try:
        cached = json.loads(CACHE.read_text())
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(cached, dict):
        return None
    fetched = cached.get("fetched_at")
    config = cached.get("config")
    if not isinstance(fetched, (int, float)) or not isinstance(config, dict):
        return None
    return cached


def write_cache(config):
    payload = {"fetched_at": time.time(), "config": config}
    try:
        CACHE.write_text(json.dumps(payload))
        os.chmod(CACHE, 0o600)
    except OSError:
        pass


def fetch_config():
    token = read_token()
    if not token:
        return None
    request = urllib.request.Request(
        BILLING_URL,
        headers={
            "Authorization": f"Bearer {token}",
            "x-grok-client-version": "1.0.41",
            "x-grok-client-identifier": "grok-shell",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=8) as response:
            body = json.loads(response.read().decode())
    except (OSError, urllib.error.URLError, json.JSONDecodeError, TimeoutError):
        return None
    config = body.get("config") if isinstance(body, dict) else None
    if not isinstance(config, dict):
        return None
    write_cache(config)
    return config


def load_config(trigger):
    cached = read_cache()
    fresh = (
        cached is not None
        and time.time() - cached["fetched_at"] < CACHE_TTL_SECS
        and trigger != "refresh_interval"
    )
    if fresh:
        return cached["config"]
    fetched = fetch_config()
    if fetched is not None:
        return fetched
    if cached is not None:
        return cached["config"]
    return None


def number(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, dict):
        return number(value.get("val"))
    return None


def weekly_label(config):
    if not isinstance(config, dict):
        return f"{AMBER}wk ?{RESET}"
    used = number(config.get("creditUsagePercent"))
    period = config.get("currentPeriod") if isinstance(config.get("currentPeriod"), dict) else {}
    period_type = period.get("type") if isinstance(period.get("type"), str) else ""
    # A new weekly period omits creditUsagePercent until the first non-zero sample.
    if used is None and "WEEKLY" in period_type:
        used = 0.0
    if used is None:
        return f"{AMBER}wk ?{RESET}"
    left = max(0.0, min(100.0, 100.0 - used))
    text = f"wk {left:.0f}% left"
    if left <= 5:
        color = RED
    elif left <= 20:
        color = AMBER
    else:
        color = GREEN
    return f"{color}{text}{RESET}"


def main():
    payload = load_stdin()
    trigger = payload.get("trigger") if isinstance(payload.get("trigger"), str) else "state"
    parts = [basename(payload), model_name(payload)]
    context = context_label(payload)
    if context:
        parts.append(context)
    parts.append(weekly_label(load_config(trigger)))
    sys.stdout.write(" │ ".join(parts) + "\n")


if __name__ == "__main__":
    main()
