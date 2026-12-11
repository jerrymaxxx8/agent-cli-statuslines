#!/bin/sh
# Turn the status lines off and remove the links install.sh made.
#   ./uninstall.sh               all three
#   ./uninstall.sh codex         only the tools named (claude, codex, agy)
# Settings are backed up before they change. Backups made by install.sh
# are left in place, so a previous status line can be restored by hand.
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
STAMP=$(date +%Y%m%d-%H%M%S)-$$
TOOLS="${*:-claude codex agy}"

for t in $TOOLS; do
  case "$t" in claude|codex|agy) ;; *) echo "unknown tool: $t (use claude, codex, agy)" >&2; exit 2 ;; esac
done

unlink_ours() {  # remove DEST only if it is our link
  dest=$1
  case "$(readlink "$dest" 2>/dev/null || true)" in
    "$ROOT"/*) rm -f "$dest"; echo "  link     removed   $dest" ;;
    *) echo "  link     skipped   $dest (not a link into this repository)" ;;
  esac
}

json_remove() {
  file=$1
  [ -f "$file" ] && /usr/bin/jq -e 'has("statusLine")' "$file" >/dev/null 2>&1 || { echo "  settings ok        $file"; return; }
  cp -p "$file" "$file.bak-$STAMP"
  tmp="$file.tmp-$$"
  /usr/bin/jq 'del(.statusLine)' "$file" > "$tmp"
  chmod "$(stat -f %Lp "$file")" "$tmp"
  mv "$tmp" "$file"
  echo "  settings updated   $file (backup: $file.bak-$STAMP)"
}

for t in $TOOLS; do
  case "$t" in
  claude)
    echo "Claude Code"
    unlink_ours "$HOME/.claude/statusline.sh"
    json_remove "$HOME/.claude/settings.json"
    ;;
  agy)
    echo "Antigravity CLI"
    unlink_ours "$HOME/.config/agy/statusline.sh"
    json_remove "$HOME/.gemini/antigravity-cli/settings.json"
    ;;
  codex)
    echo "Codex"
    unlink_ours "$HOME/.codex/statusline/statusline.py"
    cfg="$HOME/.codex/config.toml"
    if [ -f "$cfg" ]; then
      cp -p "$cfg" "$cfg.bak-$STAMP"
      rm_toml() { python3 "$ROOT/tools/codex_toml.py" remove "$cfg" "$@" >/dev/null; }
      rm_toml features tui_extensions_statusline
      rm_toml tui status_line_provider
      rm_toml tui status_line
      rm_toml tui status_line_use_colors
      rm_toml mcp_servers.codex-statusline command
      rm_toml mcp_servers.codex-statusline args
      if cmp -s "$cfg" "$cfg.bak-$STAMP"; then
        rm -f "$cfg.bak-$STAMP"; echo "  settings ok        $cfg"
      else
        echo "  settings updated   $cfg (backup: $cfg.bak-$STAMP)"
      fi
    fi
    ;;
  esac
done
echo "Done. Restart Claude Code, Codex and agy if they are running."
