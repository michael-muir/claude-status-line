#!/usr/bin/env bash
# Removes claude-status-line from ~/.claude and settings.json.
set -euo pipefail

CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"
CMD="~/.claude/claude-status-line/statusline.sh"
HOOK_CMD="~/.claude/claude-status-line/statusline-stamp.sh"

if [ -f "$SETTINGS" ] && command -v jq >/dev/null 2>&1; then
  cp "$SETTINGS" "$SETTINGS.bak.$(date +%s)"
  tmp="$(mktemp)"
  jq --arg c "$CMD" --arg h "$HOOK_CMD" '
    (if .statusLine.command == $c then del(.statusLine) else . end)
    | if .hooks then
        .hooks |= with_entries(
          .value |= map(.hooks |= map(select(.command != $h))
                        | select((.hooks | length) > 0))
          | select((.value | length) > 0))
        | if .hooks == {} then del(.hooks) else . end
      else . end
  ' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
  echo "Cleaned $SETTINGS"
fi

rm -rf "$CLAUDE_DIR/claude-status-line" "$CLAUDE_DIR/cache-timer"
echo "Removed claude-status-line files."
