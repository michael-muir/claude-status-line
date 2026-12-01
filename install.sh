#!/usr/bin/env bash
# Installs claude-status-line into ~/.claude/claude-status-line and wires up
# settings.json.
#   ./install.sh            status line + cache-timer hooks (recommended)
#   ./install.sh --no-hooks status line only (cache timer uses transcript mtime)
set -euo pipefail

CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
DEST="$CLAUDE_DIR/claude-status-line"
SETTINGS="$CLAUDE_DIR/settings.json"
HERE="$(cd "$(dirname "$0")" && pwd)"
CMD="~/.claude/claude-status-line/statusline.sh"
HOOK_CMD="~/.claude/claude-status-line/statusline-stamp.sh"
WITH_HOOKS=1
[ "${1:-}" = "--no-hooks" ] && WITH_HOOKS=0

command -v jq >/dev/null 2>&1 || { echo "jq is required for install (brew install jq / apt install jq)"; exit 1; }

mkdir -p "$DEST"
install -m 0755 "$HERE/statusline.sh" "$DEST/statusline.sh"
install -m 0755 "$HERE/statusline-stamp.sh" "$DEST/statusline-stamp.sh"
echo "Copied scripts to $DEST"

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak.$(date +%s)"

existing="$(jq -r '.statusLine.command // empty' "$SETTINGS")"
if [ -n "$existing" ] && [ "$existing" != "$CMD" ]; then
  echo "Note: replacing existing statusLine command: $existing"
  echo "      (your script itself is untouched; restore it from the settings backup if needed)"
fi

tmp="$(mktemp)"
jq --arg c "$CMD" '.statusLine = {"type":"command","command":$c,"padding":0}' "$SETTINGS" > "$tmp"

if [ "$WITH_HOOKS" = 1 ]; then
  jq --arg c "$HOOK_CMD" '
    def addhook(ev):
      .hooks[ev] = ((.hooks[ev] // [])
        | if any(.[]?; any(.hooks[]?; .command == $c)) then .
          else . + [{"hooks":[{"type":"command","command":$c}]}] end);
    .hooks = (.hooks // {}) | addhook("UserPromptSubmit") | addhook("PostToolUse")
  ' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"
fi

mv "$tmp" "$SETTINGS"
echo "Updated $SETTINGS (backup saved alongside)"
echo "Restart Claude Code (or run /hooks) to see the new status line."
