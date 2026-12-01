#!/usr/bin/env bash
# Hook helper for claude-status-line (cache timer): records "now" for the current session.
# Wire it to UserPromptSubmit and PostToolUse (see README). Claude Code passes
# the hook payload as JSON on stdin; we only need session_id.

STAMP_DIR="${CACHE_TIMER_DIR:-$HOME/.claude/cache-timer}"
input="$(cat 2>/dev/null || true)"

if command -v jq >/dev/null 2>&1; then
  sid="$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)"
else
  sid="$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
fi

# Only allow safe file names
case "$sid" in
  ""|*[!A-Za-z0-9_-]*) exit 0 ;;
esac

mkdir -p "$STAMP_DIR" 2>/dev/null || exit 0
date +%s > "$STAMP_DIR/$sid"

# Housekeeping: drop stamps older than 7 days
find "$STAMP_DIR" -type f -mtime +7 -delete 2>/dev/null || true
exit 0
