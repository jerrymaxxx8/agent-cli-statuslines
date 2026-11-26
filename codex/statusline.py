"""A Codex statusline provider using newline-delimited MCP over stdio."""

import json
import sys
import time


URI = "ui://codex-statusline/footer"
TOOL = {
    "name": "statusline",
    "title": "Codex 中文状态栏",
    "description": "Render the local Codex footer with context usage and quota countdowns.",
    "inputSchema": {"type": "object", "properties": {}},
    "annotations": {"readOnlyHint": True},
    "_meta": {
        "openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}
    },
}


def compact_token_count(tokens):
    if tokens >= 1_000_000:
        millions = f"{tokens / 1_000_000:.2f}".rstrip("0").rstrip(".")
        return f"{millions}M"
    if tokens >= 1000:
        return f"{tokens / 1000:.0f}k"
    return str(tokens)


def context_label(context):
    used_percentage = context.get("used_percentage")
    if used_percentage is None:
        return None

    label = f"上下文 {used_percentage}%"
    used = context.get("used_tokens")
    window = context.get("context_window_size")
    if used is not None and window and window > 0:
        label += f"({compact_token_count(used)}/{compact_token_count(window)})"
    return label


def reset_countdown(resets_at, now):
    if resets_at is None:
        return ""

    seconds = max(0, resets_at - now)
    hours, minutes = divmod(int(seconds // 60), 60)
    days, hours = divmod(hours, 24)
    if days:
        return f"({days}d{hours}h)"
    if hours:
        return f"({hours}h{minutes}m)"
    if 0 < seconds < 60:
        return "(<1m)"
    return f"({minutes}m)"


def quota_label(name, window, now):
    if not window or window.get("used_percent") is None:
        return None
    remaining = min(100, max(0, 100 - window["used_percent"]))
    return f"{name} {remaining:.0f}%{reset_countdown(window.get('resets_at'), now)}"


def quota_labels(rate_limits):
    """Read the five-hour and weekly windows from the Codex quota pool."""
    codex_limits = next((item for item in rate_limits if item["limit_id"] == "codex"), {})
    primary = codex_limits.get("primary_limit") or {}
    secondary = codex_limits.get("secondary_limit") or {}
    five_hour = weekly = None
    for window in (primary, secondary):
        minutes = window.get("window_minutes")
        if minutes is None:
            continue
        # Match Codex's five percent tolerance for a rate-limit window.
        if five_hour is None and 285 <= minutes <= 315:
            five_hour = window
        elif weekly is None and minutes == 7 * 24 * 60:
            weekly = window
    if weekly is None and secondary.get("window_minutes") is None:
        weekly = secondary

    now = time.time()
    return quota_label("5h", five_hour, now), quota_label("周", weekly, now)


def approval_mode_label(thread):
    permissions = thread.get("permissions") or {}
    profile = permissions.get("profile_id")
    name = permissions.get("display_name")
    if profile == ":read-only" or name == "Read Only":
        return "Read"
    if (
        profile == ":danger-full-access"
        or name == "Full Access"
        or permissions.get("type") == "disabled"
    ):
        return "Full"

    approval = thread.get("approval") or {}
    policy = approval.get("policy")
    if policy == "on-request":
        return "Auto" if approval.get("reviewer") == "auto-review" else "Ask"
    return policy


def render(state):
    """Render the statusline using the current thread snapshot."""
    thread = state.get("thread", {})
    model = thread.get("model", {})
    model_name = model.get("display_name") or "loading"
    reasoning = model.get("reasoning_level") or "default"
    tier = (model.get("service_tier_display_name") or "").lower()
    model_label = " ".join(part for part in (model_name, reasoning, tier) if part)

    context = thread.get("usage", {}).get("context", {})
    five_hour_label, weekly_label = quota_labels(state.get("account", {}).get("rate_limits", []))
    run_state = thread.get("agent", {}).get("state", "").capitalize()

    quota_color = "#77B5FE"
    segments = (
        (model_label, "#F4A261"),
        (context_label(context), "#8BCD85"),
        (five_hour_label, quota_color),
        (weekly_label, quota_color),
        (run_state, "#C299FF"),
        (approval_mode_label(thread), "#F1D46B"),
        (state.get("app", {}).get("cli_version"), "#FFFFFF"),
    )
    children = []
    for label, color in segments:
        if not label:
            continue
        if children:
            children.append("·")
        children.append({"type": "text", "props": {"color": color}, "children": [label]})
    return {"type": "row", "props": {"gap": 1, "wrap": "nowrap"}, "children": children}


def respond(method, params):
    if method == "initialize":
        return {
            "protocolVersion": "2025-06-18",
            "capabilities": {"tools": {}, "resources": {}},
            "serverInfo": {"name": "codex-statusline", "version": "1.0"},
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
