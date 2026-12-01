#!/usr/bin/env bash
# claude-status-line — Claude Code status line showing time since the last
# API activity, as a proxy for the prompt cache TTL.
#
# Claude Code pipes a JSON object to the status line command on stdin.
# This script finds the last activity time for the *current session* and
# prints a color-coded timer.
#
# Activity source (first one found wins):
#   1. Hook stamp file  ~/.claude/cache-timer/<session_id>  (written by the
#      optional hooks; most precise)
#   2. Modification time of the session transcript (zero-config fallback)
#
# Environment:
#   CACHE_TIMER_TTL     cache lifetime in seconds (default 300; use 3600 for
#                       the 1-hour cache)
#   CACHE_TIMER_PLAIN   set to 1 to disable ANSI colors
#   CACHE_TIMER_PREFIX  text before the timer (default "cache ")

set -u

TTL="${CACHE_TIMER_TTL:-300}"
PREFIX="${CACHE_TIMER_PREFIX-cache }"
STAMP_DIR="${CACHE_TIMER_DIR:-$HOME/.claude/cache-timer}"

input="$(cat 2>/dev/null || true)"

json_field() {
  # json_field <key> — extract a top-level string field from $input
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$input" | jq -r --arg k "$1" '.[$k] // empty' 2>/dev/null
  else
    printf '%s' "$input" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n1
  fi
}

file_mtime() {
  # Portable mtime in epoch seconds (GNU stat, then BSD/macOS stat)
  stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null
}

session_id="$(json_field session_id)"
transcript="$(json_field transcript_path)"

last=""
if [ -n "$session_id" ] && [ -f "$STAMP_DIR/$session_id" ]; then
  last="$(tr -dc '0-9' < "$STAMP_DIR/$session_id")"
fi
if [ -z "$last" ] && [ -n "$transcript" ] && [ -f "$transcript" ]; then
  last="$(file_mtime "$transcript")"
fi

# Nothing yet (new session before the first message)
if [ -z "$last" ]; then
  exit 0
fi

now="$(date +%s)"
elapsed=$(( now - last ))
[ "$elapsed" -lt 0 ] && elapsed=0

if [ "${CACHE_TIMER_PLAIN:-0}" = "1" ]; then
  GREEN="" YELLOW="" RED="" DIM="" RESET=""
else
  GREEN=$'\033[32m' YELLOW=$'\033[33m' RED=$'\033[31m' DIM=$'\033[2m' RESET=$'\033[0m'
fi

# Thresholds scale with TTL: green < 60%, yellow < 80%, red < 100%, then expired
warn=$(( TTL * 60 / 100 ))
crit=$(( TTL * 80 / 100 ))

fmt() {
  local s=$1
  if [ "$s" -ge 3600 ]; then
    printf '%dh%02dm' $(( s / 3600 )) $(( s % 3600 / 60 ))
  else
    printf '%d:%02d' $(( s / 60 )) $(( s % 60 ))
  fi
}

if [ "$elapsed" -ge "$TTL" ]; then
  printf '%s%s%s expired%s' "$RED" "$PREFIX" "$(fmt "$elapsed")" "$RESET"
elif [ "$elapsed" -ge "$crit" ]; then
  printf '%s%s%s%s %s(%s left)%s' "$RED" "$PREFIX" "$(fmt "$elapsed")" "$RESET" "$DIM" "$(fmt $(( TTL - elapsed )))" "$RESET"
elif [ "$elapsed" -ge "$warn" ]; then
  printf '%s%s%s%s' "$YELLOW" "$PREFIX" "$(fmt "$elapsed")" "$RESET"
else
  printf '%s%s%s%s' "$GREEN" "$PREFIX" "$(fmt "$elapsed")" "$RESET"
fi
