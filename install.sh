#!/bin/sh
# Link the status line scripts into place and turn them on.
#   ./install.sh                 Claude Code, Codex and Antigravity CLI
#   ./install.sh claude codex    only the tools named (claude, codex, agy)
# Existing files are moved aside as <file>.bak-<time>; settings are only
# rewritten when they differ, after a backup. Safe to run again.
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
STAMP=$(date +%Y%m%d-%H%M%S)-$$
TOOLS="${*:-claude codex agy}"

for t in $TOOLS; do
  case "$t" in claude|codex|agy) ;; *) echo "unknown tool: $t (use claude, codex, agy)" >&2; exit 2 ;; esac
done
[ -x /usr/bin/jq ] || { echo "error: /usr/bin/jq not found (it ships with recent macOS)" >&2; exit 1; }

link() {  # link SOURCE DEST
  src=$1; dest=$2
  mkdir -p "$(dirname "$dest")"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    echo "  link     ok        $dest"
    return
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    mv "$dest" "$dest.bak-$STAMP"
    echo "  backup             $dest.bak-$STAMP"
  fi
  ln -s "$src" "$dest"
  echo "  link     created   $dest -> $src"
}

json_statusline() {  # json_statusline SETTINGS_FILE JSON_VALUE
  file=$1; value=$2
  mkdir -p "$(dirname "$file")"
  created=0
  [ -f "$file" ] || { printf '{}\n' > "$file"; chmod 600 "$file"; created=1; }
  current=$(/usr/bin/jq -c '.statusLine // empty' "$file")
  wanted=$(printf '%s' "$value" | /usr/bin/jq -c .)
  if [ "$current" = "$wanted" ]; then
    echo "  settings ok        $file"
    return
  fi
  [ "$created" -eq 1 ] || cp -p "$file" "$file.bak-$STAMP"
  tmp="$file.tmp-$$"
  /usr/bin/jq --argjson v "$value" '.statusLine = $v' "$file" > "$tmp"
  chmod "$(stat -f %Lp "$file")" "$tmp"
  mv "$tmp" "$file"
  if [ "$created" -eq 1 ]; then
    echo "  settings created   $file"
  else
    echo "  settings updated   $file (backup: $file.bak-$STAMP)"
  fi
}

for t in $TOOLS; do
  case "$t" in
  claude)
    echo "Claude Code"
    link "$ROOT/claude-code/statusline.sh" "$HOME/.claude/statusline.sh"
    json_statusline "$HOME/.claude/settings.json" \
      '{"type":"command","command":"bash ~/.claude/statusline.sh","padding":0}'
    ;;
  agy)
    echo "Antigravity CLI"
    link "$ROOT/antigravity-cli/statusline.sh" "$HOME/.config/agy/statusline.sh"
    json_statusline "$HOME/.gemini/antigravity-cli/settings.json" \
      '{"type":"command","command":"sh ~/.config/agy/statusline.sh","enabled":true}'
    ;;
  codex)
    echo "Codex"
    python3 -c '' 2>/dev/null || { echo "error: python3 is needed (xcode-select --install)" >&2; exit 1; }
    link "$ROOT/codex/statusline.py" "$HOME/.codex/statusline/statusline.py"
    cfg="$HOME/.codex/config.toml"
    mkdir -p "$HOME/.codex"
    if [ -f "$cfg" ]; then cfg_new=0; else : > "$cfg"; cfg_new=1; fi
    cp -p "$cfg" "$cfg.bak-$STAMP"
    set_toml() { python3 "$ROOT/tools/codex_toml.py" set "$cfg" "$@" >/dev/null; }
    set_toml features tui_extensions_statusline true
    set_toml tui status_line_provider '{ server = "codex-statusline", tool = "statusline" }'
    set_toml tui status_line '["model-with-reasoning", "context-used", "weekly-limit", "run-state", "approval-mode", "codex-version"]'
    set_toml tui status_line_use_colors false
    set_toml mcp_servers.codex-statusline command '"/usr/bin/python3"'
    set_toml mcp_servers.codex-statusline args "[\"-u\", \"$HOME/.codex/statusline/statusline.py\"]"
    if cmp -s "$cfg" "$cfg.bak-$STAMP"; then
      rm -f "$cfg.bak-$STAMP"
      echo "  settings ok        $cfg"
    elif [ "$cfg_new" -eq 1 ]; then
      rm -f "$cfg.bak-$STAMP"
      echo "  settings created   $cfg"
    else
      echo "  settings updated   $cfg (backup: $cfg.bak-$STAMP)"
    fi
    ;;
  esac
done
echo "Done. Restart Codex and agy to pick up the change; Claude Code reloads it by itself."
