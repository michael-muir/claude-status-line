#!/usr/bin/env bash
# Removes claude-status-line from ~/.claude and settings.json.
set -euo pipefail

CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"

if [ -f "$SETTINGS" ] && command -v jq >/dev/null 2>&1; then
  cp "$SETTINGS" "$SETTINGS.bak.$(date +%s)"
  tmp="$(mktemp)"
  jq '
    (if .statusLine.command == "~/.claude/cache-timer.sh" then del(.statusLine) else . end)
    | if .hooks then
        .hooks |= with_entries(
          .value |= map(.hooks |= map(select(.command != "~/.claude/cache-timer-stamp.sh"))
                        | select((.hooks | length) > 0))
          | select((.value | length) > 0))
      else . end
  ' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"
  echo "Cleaned $SETTINGS"
fi

rm -f "$CLAUDE_DIR/cache-timer.sh" "$CLAUDE_DIR/cache-timer-stamp.sh"
rm -rf "$CLAUDE_DIR/cache-timer"
echo "Removed claude-status-line files."
