"""A Codex statusline provider using newline-delimited MCP over stdio."""

import json
import time
import sys
import subprocess
from pathlib import Path


SUPPORT = json.loads(Path(__file__).with_name("ui-extensions-versioning.json").read_text())
URI = "ui://tkhwang-statusline/footer"
TOOL = {
    "name": "statusline",
    "title": "TK Hwang · Repo & limits",
    "description": "Show the repository, branch, model and usage in the Codex footer.",
    "inputSchema": {"type": "object", "properties": {}},
    "_meta": {
        "openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}
    },
}


def git(cwd, *args):
    try:
        return subprocess.check_output(
            ["git", *args], cwd=cwd, stderr=subprocess.DEVNULL,
            timeout=0.6, text=True, errors="replace"
        ).strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def field(label, color):
    return {"type": "text", "props": {"color": color}, "children": [label]}


def reset_suffix(timestamp):
    if not isinstance(timestamp, (int, float)):
        return ""
    seconds = timestamp - int(time.time())
    if seconds <= 0:
        return ""
    hours, minutes = divmod(int(seconds) // 60, 60)
    if hours >= 24:
        return f" ({hours // 24}d{hours % 24}h)"
    return f" ({hours}h{minutes:02d}m)" if hours else f" ({minutes}m)"


def usage(label, used, resets_at=None):
    percent = max(0, min(100, int(used + 0.5)))
    color = "red" if percent >= 80 else "yellow" if percent >= 50 else "green"
    return field(f"{label} {percent}%{reset_suffix(resets_at)}", color)


def render(state):
    version = state.get("app", {}).get("ui_extensions_version") or 1
    if version < SUPPORT["version"]:
        return None
    thread = state.get("thread", {})
    cwd = thread.get("workspace", {}).get("cwd")
    model = thread.get("model") or {}
    items = []
    if cwd:
        root = git(cwd, "rev-parse", "--show-toplevel")
        items.append(field(Path(root or cwd).name or "/", "status-path"))
        if root:
            branch = git(cwd, "symbolic-ref", "--short", "HEAD") or git(
                cwd, "rev-parse", "--short", "HEAD"
            )
            if branch:
                items.append(field(branch, "status-branch"))
    name = model.get("display_name") or model.get("id")
    if name:
        items.append(field(name, "status-model"))
    if model.get("reasoning_level"):
        items.append(field(model["reasoning_level"], "magenta"))

    context = (thread.get("usage") or {}).get("context") or {}
    used = context.get("used_percentage")
    if used is None and context.get("context_window_size") and context.get("used_tokens") is not None:
        used = 100 * context["used_tokens"] / context["context_window_size"]
    if used is not None:
        items.append(usage("ctx", used))

    limits = (state.get("account") or {}).get("rate_limits") or []
    quota = next((item for item in limits if item.get("limit_id") == "codex"), None)
    if quota is None and len(limits) == 1:
        quota = limits[0]
    windows = [(quota or {}).get(key) or {} for key in ("primary_limit", "secondary_limit")]
    for window in sorted(windows, key=lambda w: w.get("window_minutes") or 0):
        minutes = window.get("window_minutes")
        if minutes and window.get("used_percent") is not None:
            label = {300: "5h", 10080: "7d"}.get(minutes, f"{minutes}m")
            items.append(usage(label, window["used_percent"], window.get("resets_at")))

    if not items:
        return None
    children = []
    for item in items:
        if children:
            children.append(field("│", "status-metadata"))
        children.append(item)
    return {
        "type": "row",
        "props": {"gap": 1, "rowGap": 0, "wrap": "wrap"},
        "children": children,
    }


def respond(method, params):
    if method == "initialize":
        return {
            "protocolVersion": "2025-06-18",
            "capabilities": {"tools": {}, "resources": {}},
            "serverInfo": {"name": "tkhwang-statusline", "version": "1.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [TOOL]}
    if method == "tools/call":
        if params.get("name") != TOOL["name"]:
            raise ValueError("Unknown tool name")
        return {
            "content": [{"type": "text", "text": f"The statusline resource is {URI}."}]
        }
    if method == "resources/list":
        return {
            "resources": [
                {"name": "footer", "uri": URI, "mimeType": "application/json"}
            ]
        }
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read":
        if params.get("uri") != URI:
            raise ValueError("Unknown resource URI")
        state = params.get("_meta", {}).get("com.openai/codex-statusline-state", {})
        return {
            "contents": [
                {
                    "uri": URI,
                    "mimeType": "application/json",
                    "text": json.dumps(render(state), ensure_ascii=False),
                }
            ]
        }
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(
                request.get("method"), str
            ):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params", {}))
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (TypeError, ValueError, AttributeError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    main()
