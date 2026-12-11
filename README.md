<div align="center">

# agent-cli-statuslines

**One status line design for three AI coding CLIs: Claude Code, Codex and Antigravity CLI.**

Model, context, 5-hour and weekly quota with reset countdowns, run state and version, in the same order and colors everywhere. One command sets it up on a new Mac.

[![Claude Code](https://img.shields.io/badge/Claude%20Code-statusLine-D97757)](#claude-code)
[![Codex](https://img.shields.io/badge/Codex-status%20line%20provider-1f2328)](#codex)
[![Antigravity CLI](https://img.shields.io/badge/Antigravity%20CLI-statusLine-4285F4)](#antigravity-cli)
[![License: MIT](https://img.shields.io/badge/license-MIT-2da44e)](LICENSE)

**English** · [简体中文](README_zh.md)

[Preview](#preview) · [Fields](#what-each-field-means) · [Install](#install) · [New Mac](#setting-up-a-new-mac) · [How it works](#how-each-one-works) · [Customize](#customize)

</div>

> [!NOTE]
> Not affiliated with Anthropic, OpenAI or Google. Labels inside the status lines are in Chinese (上下文 = context, 周 = week, 费用 = cost, 积分 = credits).

## Preview

<p align="center"><img src="docs/assets/preview.svg" alt="Three status lines on a dark terminal: Claude Code shows Opus 5.5 high, context 23 percent, 5h 88 percent, week 53 percent, cost 0.49 dollars and version; Codex shows gpt-6-luna xhigh priority, context 31 percent, 5h 80 percent, week 62 percent, Idle, Auto and version; Antigravity CLI shows Gemini 4 Neon xhigh, context 9 percent, 5h 81 percent, week 64 percent, A/O 100/92 percent, Ready, Auto and version" width="100%"></p>

The numbers are sample data. The image is produced by running the real scripts on it ([`tools/preview.py`](tools/preview.py)).

## What each field means

| Field | Color | Example | Meaning |
| :-- | :-- | :-- | :-- |
| Model and effort | orange | `Opus 5.5 high` | Current model and reasoning level (Codex adds the service tier) |
| Context | green | `上下文 23%(230k/1M)` | Share of the context window in use, then tokens used / window size |
| 5-hour quota | blue | `5h 88%(3h31m)` | Quota **left** in the 5-hour window, and time until it resets |
| Weekly quota | blue | `周 53%(4d4h)` | Quota left this week, and time until it resets |
| State | purple | `Ready`, `Idle` | The agent's current state as the CLI reports it (Codex and agy) |
| Mode | yellow | `Auto` | Approval or cycle mode (Codex and agy) |
| Version | white | `v2.1.345` | CLI version |

Tool-specific extras:

- **Claude Code** shows the session cost (`费用 $0.49`, the API-price estimate Claude Code reports) instead of state and mode.
- **Codex** shows the approval mode as `Read`, `Ask`, `Auto` (auto-review) or `Full`.
- **Antigravity CLI** also shows the other model pool's quota (`A/O` for Anthropic/OpenAI models while you use Gemini, `Gem` the other way round), cost and AI credits when agy reports them, and the cycle mode (`Auto`, `Plan`, `Accept-Edits`).

Fields the tool does not report are left out rather than shown as empty.

## Install

Requirements: macOS with `/usr/bin/jq` (included in recent macOS) and, for Codex, `python3` (from the Xcode command-line tools). Used with Claude Code 2.1.345, Codex 0.174.0 and agy 1.5.25.

```sh
git clone https://github.com/jerrymaxxx8/agent-cli-statuslines.git ~/GitHub-Projects/agent-cli-statuslines
cd ~/GitHub-Projects/agent-cli-statuslines
./install.sh                 # all three
./install.sh claude codex    # or only some: claude, codex, agy
```

Then restart the CLIs that are running.

| Tool | Script is linked at | Setting written |
| :-- | :-- | :-- |
| Claude Code | `~/.claude/statusline.sh` | `statusLine` in `~/.claude/settings.json` |
| Codex | `~/.codex/statusline/statusline.py` | in `~/.codex/config.toml`: `tui_extensions_statusline` under `[features]`, `status_line_provider`, `status_line` and `status_line_use_colors` under `[tui]`, and the `[mcp_servers.codex-statusline]` server |
| Antigravity CLI | `~/.config/agy/statusline.sh` | `statusLine` in `~/.gemini/antigravity-cli/settings.json` |

What the installer does and does not do:

- The scripts are **symbolic links** into the clone, so `git pull` updates all three. Keep the clone where it is; if you move it, run `./install.sh` again.
- An existing file at a link path is moved aside as `<file>.bak-<time>`, never deleted.
- Settings are only rewritten when they differ, after a backup. Other settings are left exactly as they were. The Codex file is edited line by line by [`tools/codex_toml.py`](tools/codex_toml.py), which stops without changing anything if the keys are written in a form it cannot edit safely.
- Running it again changes nothing.

The snippets in [`claude-code/settings.example.json`](claude-code/settings.example.json), [`codex/config.example.toml`](codex/config.example.toml) and [`antigravity-cli/settings.example.json`](antigravity-cli/settings.example.json) show the same settings for manual setup.

## Setting up a new Mac

```sh
git clone https://github.com/jerrymaxxx8/agent-cli-statuslines.git ~/GitHub-Projects/agent-cli-statuslines
~/GitHub-Projects/agent-cli-statuslines/install.sh
```

That is all: the three status lines look the same as on the old Mac.

To change a status line later, edit the file in the clone (or through its link; it is the same file), commit and push. On other Macs, `git pull` is enough.

## How each one works

### Claude Code

Claude Code runs the command in `statusLine` and passes a JSON snapshot of the session on stdin. [`statusline.sh`](claude-code/statusline.sh) reads it with one `jq` call and prints one colored line. It uses true color when the terminal supports it and falls back to 256 colors otherwise, and runs on the bash 3.2 that ships with macOS.

### Codex

Codex does not run a shell command for its status line. With the experimental `tui_extensions_statusline` feature turned on, it asks an MCP server named in `status_line_provider` to draw the footer. [`statusline.py`](codex/statusline.py) is that server: a small stdio JSON-RPC loop using only the Python standard library. On each `resources/read` call, Codex passes the session state in `_meta["com.openai/codex-statusline-state"]`, and the script returns a row of colored text segments.

Because the feature is experimental, a future Codex release may rename or change it. If the status line disappears after a Codex update, check its release notes.

### Antigravity CLI

agy runs the command in `statusLine` with a JSON snapshot on stdin, like Claude Code. [`statusline.sh`](antigravity-cli/statusline.sh) is a single `/usr/bin/jq` program with no other processes or network calls. It accepts several field names for the same value (for example `remaining_fraction`, `remaining_percentage` or `used_percentage` for a quota), so it keeps working when agy reports a value under another name, and it picks the quota buckets that belong to the model family in use.

## Customize

- **Colors** are defined at the top of each script.
- **Countdown and token formats** are in small helper functions in each script.
- After a change, `python3 tools/preview.py` regenerates [`docs/assets/preview.svg`](docs/assets/preview.svg) from the real scripts.

## Uninstall

```sh
./uninstall.sh               # all three
./uninstall.sh codex         # or only some
```

It removes the links that point into this clone and the settings `install.sh` added, after backing up the settings files. Backups from `install.sh` stay in place, so an earlier status line can be restored by hand.

## Files

```
claude-code/   statusline.sh, settings.example.json
codex/         statusline.py, config.example.toml
antigravity-cli/  statusline.sh, settings.example.json
install.sh / uninstall.sh
tools/codex_toml.py   edits single-line keys in ~/.codex/config.toml
tools/preview.py      renders docs/assets/preview.svg
```

## License

[MIT](LICENSE)
