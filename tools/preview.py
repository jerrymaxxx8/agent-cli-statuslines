#!/usr/bin/env python3
"""Render docs/assets/preview.svg by running the three status lines on sample data.

The numbers are made up; the output is whatever the real scripts print for them.
  python3 tools/preview.py
"""
import json
import os
import re
import subprocess
import sys
import time
from xml.sax.saxutils import escape

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "codex"))
import statusline as codex  # noqa: E402

NOW = int(time.time())
H, D = 3600, 86400

CLAUDE_INPUT = {
    "model": {"display_name": "Opus 5.5"},
    "effort": {"level": "high"},
    "context_window": {
        "used_percentage": 23,
        "context_window_size": 1_000_000,
        "current_usage": {"input_tokens": 12_000, "cache_read_input_tokens": 214_000,
                          "cache_creation_input_tokens": 4_000},
    },
    "rate_limits": {
        "five_hour": {"used_percentage": 12, "resets_at": NOW + 3 * H + 31 * 60 + 30},
        "seven_day": {"used_percentage": 47, "resets_at": NOW + 4 * D + 4 * H + 30},
    },
    "cost": {"total_cost_usd": 0.49},
    "version": "2.1.345",
}

AGY_INPUT = {
    "model": {"display_name": "Gemini 4 Neon (XHigh)"},
    "context_window": {
        "used_percentage": 9,
        "context_window_size": 1_000_000,
        "current_usage": {"input_tokens": 90_000},
    },
    "quota": {
        "gemini_5h": {"remaining_fraction": 0.81, "reset_in_seconds": 2 * H + 15 * 60 + 30},
        "gemini_weekly": {"remaining_fraction": 0.64, "reset_in_seconds": 5 * D + 6 * H + 30},
        "claude_5h": {"remaining_fraction": 1.0},
        "claude_weekly": {"remaining_fraction": 0.92},
    },
    "agent_state": "idle",
    "cycle_mode": "auto",
    "version": "1.5.25",
}

CODEX_STATE = {
    "thread": {
        "model": {"display_name": "gpt-6-luna", "reasoning_level": "xhigh",
                  "service_tier_display_name": "Priority"},
        "usage": {"context": {"used_percentage": 31, "used_tokens": 82_000,
                              "context_window_size": 258_000}},
        "agent": {"state": "idle"},
        "approval": {"policy": "on-request", "reviewer": "auto-review"},
        "permissions": {},
    },
    "account": {"rate_limits": [{
        "limit_id": "codex",
        "primary_limit": {"window_minutes": 300, "used_percent": 20, "resets_at": NOW + 1 * H + 42 * 60 + 30},
        "secondary_limit": {"window_minutes": 10080, "used_percent": 38, "resets_at": NOW + 3 * D + 9 * H + 30},
    }]},
    "app": {"cli_version": "0.174.0"},
}

SGR = re.compile(r"\x1b\[([0-9;]*)m")
XTERM = {35: "#AF5FFF"}  # magenta, used by the agy cost and credit fields


def xterm256(n):
    if n < 16:
        return "#C0C0C0"
    if n >= 232:
        v = 8 + (n - 232) * 10
        return f"#{v:02X}{v:02X}{v:02X}"
    n -= 16
    steps = [0, 95, 135, 175, 215, 255]
    return "#{:02X}{:02X}{:02X}".format(steps[n // 36], steps[(n // 6) % 6], steps[n % 6])


def ansi_runs(text):
    """Split ANSI-colored text into (text, color, bold) runs."""
    runs, color, bold, pos = [], None, False, 0
    for m in SGR.finditer(text):
        if m.start() > pos:
            runs.append((text[pos:m.start()], color, bold))
        codes = [int(c) for c in m.group(1).split(";") if c] or [0]
        i = 0
        while i < len(codes):
            c = codes[i]
            if c == 0:
                color, bold = None, False
            elif c == 1:
                bold = True
            elif c == 38 and codes[i + 1:i + 2] == [2] and len(codes) >= i + 5:
                color = "#{:02X}{:02X}{:02X}".format(*codes[i + 2:i + 5])
                i += 4
            elif c == 38 and codes[i + 1:i + 2] == [5] and len(codes) >= i + 3:
                color = xterm256(codes[i + 2])
                i += 2
            elif 30 <= c <= 37:
                color = XTERM.get(c, "#C0C0C0")
            i += 1
        pos = m.end()
    if pos < len(text):
        runs.append((text[pos:], color, bold))
    return [r for r in runs if r[0]]


def run_script(cmd, data):
    env = dict(os.environ, COLORTERM="truecolor")
    out = subprocess.run(cmd, input=json.dumps(data), capture_output=True, text=True, env=env, check=True)
    return out.stdout.rstrip("\n")


def codex_runs(state):
    row = codex.render(state)
    runs = []
    for child in row["children"]:
        if isinstance(child, str):
            runs.append((f" {child} ", "#8B949E", False))
        else:
            runs.append((child["children"][0], child["props"]["color"], False))
    return runs


def main():
    lines = [
        ("Claude Code", ansi_runs(run_script(["bash", os.path.join(ROOT, "claude-code/statusline.sh")], CLAUDE_INPUT))),
        ("Codex", codex_runs(CODEX_STATE)),
        ("Antigravity CLI", ansi_runs(run_script(["sh", os.path.join(ROOT, "antigravity-cli/statusline.sh")], AGY_INPUT))),
    ]
    width, row_h, top = 1080, 46, 52
    height = top + row_h * len(lines) + 26
    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
        f'<rect x="0.5" y="0.5" width="{width - 1}" height="{height - 1}" rx="12" fill="#0d1117" stroke="#30363d"/>',
        '<circle cx="24" cy="22" r="6" fill="#ff5f57"/><circle cx="44" cy="22" r="6" fill="#febc2e"/><circle cx="64" cy="22" r="6" fill="#28c840"/>',
        f'<text x="{width / 2}" y="27" text-anchor="middle" font-family="-apple-system, BlinkMacSystemFont, &#x27;Segoe UI&#x27;, Helvetica, Arial, sans-serif" font-size="13" fill="#8b949e">sample data, rendered by the real scripts</text>',
    ]
    mono = "&#x27;SF Mono&#x27;, Menlo, Consolas, &#x27;PingFang SC&#x27;, monospace"
    for i, (label, runs) in enumerate(lines):
        y = top + i * row_h
        out.append(f'<rect x="16" y="{y}" width="{width - 32}" height="{row_h - 10}" rx="6" fill="#161b22"/>')
        out.append(f'<text x="30" y="{y + 23}" font-family="-apple-system, BlinkMacSystemFont, &#x27;Segoe UI&#x27;, Helvetica, Arial, sans-serif" font-size="12" font-weight="600" fill="#8b949e">{label}</text>')
        spans = []
        for text, color, bold in runs:
            attrs = f' fill="{color or "#C9D1D9"}"' + (' font-weight="700"' if bold else "")
            spans.append(f"<tspan{attrs}>{escape(text)}</tspan>")
        out.append(f'<text x="160" y="{y + 23}" xml:space="preserve" font-family="{mono}" font-size="13">{"".join(spans)}</text>')
    out.append("</svg>")
    path = os.path.join(ROOT, "docs/assets/preview.svg")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    print(path)


if __name__ == "__main__":
    main()
