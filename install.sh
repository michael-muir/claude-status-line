#!/usr/bin/env bash
# Installs claude-status-line into ~/.claude and wires up settings.json.
#   ./install.sh            status line + hooks (recommended)
#   ./install.sh --no-hooks status line only (uses transcript mtime)
set -euo pipefail

CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"
HERE="$(cd "$(dirname "$0")" && pwd)"
WITH_HOOKS=1
[ "${1:-}" = "--no-hooks" ] && WITH_HOOKS=0

command -v jq >/dev/null 2>&1 || { echo "jq is required for install (brew install jq / apt install jq)"; exit 1; }

mkdir -p "$CLAUDE_DIR"
install -m 0755 "$HERE/cache-timer.sh" "$CLAUDE_DIR/cache-timer.sh"
install -m 0755 "$HERE/cache-timer-stamp.sh" "$CLAUDE_DIR/cache-timer-stamp.sh"
echo "Copied scripts to $CLAUDE_DIR"

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak.$(date +%s)"

existing="$(jq -r '.statusLine.command // empty' "$SETTINGS")"
if [ -n "$existing" ] && [ "$existing" != "~/.claude/cache-timer.sh" ]; then
  echo "Note: replacing existing statusLine command: $existing"
  echo "      (see README 'Combining with an existing status line' to keep both)"
fi

tmp="$(mktemp)"
jq '.statusLine = {"type":"command","command":"~/.claude/cache-timer.sh","padding":0}' "$SETTINGS" > "$tmp"

if [ "$WITH_HOOKS" = 1 ]; then
  hook='{"type":"command","command":"~/.claude/cache-timer-stamp.sh"}'
  jq --argjson h "$hook" '
    def addhook(ev):
      .hooks[ev] = ((.hooks[ev] // [])
        | if any(.[]?; any(.hooks[]?; .command == $h.command)) then .
          else . + [{"hooks":[$h]}] end);
    .hooks = (.hooks // {}) | addhook("UserPromptSubmit") | addhook("PostToolUse")
  ' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"
fi

mv "$tmp" "$SETTINGS"
echo "Updated $SETTINGS (backup saved alongside)"
echo "Restart Claude Code (or run /hooks) — the timer appears after your first message."
