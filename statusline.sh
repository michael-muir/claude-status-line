#!/usr/bin/env bash
# claude-status-line — a Claude Code status line:
#
#   ~/code/app · main · Opus 5.5 · ctx ━━━━━━┄┄┄┄ 64% · 5h:72% · 7d:90% · $0.42 · cache 1:12
#
# Claude Code pipes a JSON object to the status line command on stdin.
# Each segment reads what it needs from it and is skipped if unavailable.
#
# Environment:
#   STATUSLINE_SEGMENTS  comma-separated order
#                        (default "dir,git,model,ctx,5h,7d,cost,cache")
#   STATUSLINE_SEP       separator between segments (default " · ")
#   STATUSLINE_ICONS     set to 1 to use Nerd Font icons instead of text labels
#   STATUSLINE_CTX_BAR   set to 0 to hide the context progress bar
#   STATUSLINE_PLAIN     set to 1 to disable ANSI colors
#   CACHE_TIMER_TTL      prompt cache lifetime in seconds (default 300; 3600 for 1h)
#   CACHE_TIMER_PREFIX   text before the cache timer (default "cache ")
#   CACHE_TIMER_DIR      where hook timestamps live (default ~/.claude/cache-timer)
#
# Works with the bash 3.2 that ships with macOS.

set -u

SEGMENTS="${STATUSLINE_SEGMENTS:-dir,git,model,ctx,5h,7d,cost,cache}"
SEP="${STATUSLINE_SEP- · }"
CTX_BAR="${STATUSLINE_CTX_BAR:-1}"
TTL="${CACHE_TIMER_TTL:-300}"
CACHE_PREFIX="${CACHE_TIMER_PREFIX-cache }"
STAMP_DIR="${CACHE_TIMER_DIR:-$HOME/.claude/cache-timer}"

if [ "${STATUSLINE_PLAIN:-0}" = "1" ]; then
  RED="" GREEN="" YELLOW="" CYAN="" PURPLE="" DIM="" RESET=""
else
  RED=$'\033[31m' GREEN=$'\033[32m' YELLOW=$'\033[33m' CYAN=$'\033[36m'
  PURPLE=$'\033[1;35m' DIM=$'\033[2m' RESET=$'\033[0m'
fi

# Labels: plain text by default, Nerd Font glyphs with STATUSLINE_ICONS=1
# (glyphs written as UTF-8 bytes so this works on bash 3.2)
if [ "${STATUSLINE_ICONS:-0}" = "1" ]; then
  ICON_GIT=$'\xee\x82\xa0 '     # U+E0A0 branch
  ICON_CTX=$'\xef\x8b\x9b '     # U+F2DB chip
  ICON_CLOCK=$'\xef\x80\x97 '   # U+F017 clock
  ICON_COST=$'\xef\x85\x95'     # U+F155 dollar
else
  ICON_GIT="" ICON_CTX="ctx " ICON_CLOCK="" ICON_COST='$'
fi

input="$(cat 2>/dev/null || true)"

# field <jq-filter> [fallback-key]
# Uses jq when available. Without jq, pulls the first "key": value pair by
# name — only safe for keys that are unique in the payload; pass no
# fallback-key to skip the field when jq is missing.
if command -v jq >/dev/null 2>&1; then HAVE_JQ=1; else HAVE_JQ=0; fi
field() {
  if [ "$HAVE_JQ" = 1 ]; then
    printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null
  elif [ -n "${2:-}" ]; then
    printf '%s' "$input" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\{0,1\}\([^\",}]*\)\"\{0,1\}.*/\1/p" | head -n1
  fi
}

to_int() {  # empty or non-numeric in → empty out
  case "$1" in ""|null|*[!0-9.-]*) return 0 ;; esac
  printf '%.0f' "$1" 2>/dev/null
}
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }

# Green >= 50% remaining, yellow 21-49%, red <= 20%
color_by_remain() {
  if [ "$1" -le 20 ]; then printf '%s' "$RED"
  elif [ "$1" -le 49 ]; then printf '%s' "$YELLOW"
  else printf '%s' "$GREEN"
  fi
}

# 10-cell bar: ━━━━━━┄┄┄┄
mini_bar() {
  local pct=$1 width=10 filled i=0
  [ "$pct" -lt 0 ] && pct=0
  [ "$pct" -gt 100 ] && pct=100
  filled=$(( pct * width / 100 ))
  while [ $i -lt $filled ]; do printf '━'; i=$((i + 1)); done
  while [ $i -lt $width ]; do printf '┄'; i=$((i + 1)); done
}

cwd() {
  local d
  d="$(field '.workspace.current_dir // .cwd' current_dir)"
  [ -n "$d" ] || d="$(field '.cwd' cwd)"
  printf '%s' "$d"
}

# ---- segments ---------------------------------------------------------------

seg_dir() {
  local d
  d="$(cwd)"
  [ -n "$d" ] || return 0
  case "$d" in
    "$HOME") d="~" ;;
    "$HOME"/*) d="~${d#"$HOME"}" ;;
  esac
  printf '%s%s%s' "$CYAN" "$d" "$RESET"
}

seg_git() {
  local d branch
  d="$(cwd)"
  [ -n "$d" ] && [ -d "$d" ] || return 0
  # GIT_OPTIONAL_LOCKS=0: never take index.lock just to render a prompt
  branch="$(GIT_OPTIONAL_LOCKS=0 git -C "$d" -c core.useBuiltinFSMonitor=false \
              symbolic-ref --short -q HEAD 2>/dev/null)"
  if [ -z "$branch" ]; then
    # Detached HEAD: show the short hash instead
    branch="$(GIT_OPTIONAL_LOCKS=0 git -C "$d" rev-parse --short HEAD 2>/dev/null)"
  fi
  [ -n "$branch" ] || return 0
  printf '%s%s%s%s' "$GREEN" "$ICON_GIT" "$branch" "$RESET"
}

seg_model() {
  local model
  model="$(field '.model.display_name' display_name)"
  [ -n "$model" ] || return 0
  printf '%s%s%s' "$PURPLE" "$model" "$RESET"
}

seg_ctx() {
  local v bar=""
  v="$(to_int "$(field '.context_window.remaining_percentage' remaining_percentage)")"
  [ -n "$v" ] || return 0
  [ "$CTX_BAR" = "1" ] && bar="$(mini_bar "$v") "
  printf '%s%s%s%s%%%s' "$(color_by_remain "$v")" "$ICON_CTX" "$bar" "$v" "$RESET"
}

# Rate limits are reported as % used; we show % remaining, like ctx
seg_ratelimit() {  # <jq-path> <label>
  local used v
  used="$(to_int "$(field "$1")")"
  [ -n "$used" ] || return 0
  v=$(( 100 - used ))
  printf '%s%s%s:%s%%%s' "$(color_by_remain "$v")" "$ICON_CLOCK" "$2" "$v" "$RESET"
}
seg_5h() { seg_ratelimit '.rate_limits.five_hour.used_percentage' 5h; }
seg_7d() { seg_ratelimit '.rate_limits.seven_day.used_percentage' 7d; }

seg_cost() {
  local cost
  cost="$(field '.cost.total_cost_usd' total_cost_usd)"
  case "$cost" in ""|0|0.0|null) return 0 ;; esac
  cost="$(printf '%.2f' "$cost" 2>/dev/null)" || return 0
  [ "$cost" = "0.00" ] && return 0
  printf '%s%s%s%s' "$DIM" "$ICON_COST" "$cost" "$RESET"
}

fmt_dur() {
  local s=$1
  if [ "$s" -ge 3600 ]; then
    printf '%dh%02dm' $(( s / 3600 )) $(( s % 3600 / 60 ))
  else
    printf '%d:%02d' $(( s / 60 )) $(( s % 60 ))
  fi
}

seg_cache() {
  local sid transcript last="" now elapsed warn crit
  sid="$(field '.session_id' session_id)"
  transcript="$(field '.transcript_path' transcript_path)"

  # 1. Hook stamp (most precise)  2. transcript mtime (zero-config fallback)
  if [ -n "$sid" ] && [ -f "$STAMP_DIR/$sid" ]; then
    last="$(tr -dc '0-9' < "$STAMP_DIR/$sid")"
  fi
  if [ -z "$last" ] && [ -n "$transcript" ] && [ -f "$transcript" ]; then
    last="$(file_mtime "$transcript")"
  fi
  [ -n "$last" ] || return 0   # new session, nothing sent yet

  now="$(date +%s)"
  elapsed=$(( now - last ))
  [ "$elapsed" -lt 0 ] && elapsed=0
  warn=$(( TTL * 60 / 100 ))
  crit=$(( TTL * 80 / 100 ))

  if [ "$elapsed" -ge "$TTL" ]; then
    printf '%s%s%s expired%s' "$RED" "$CACHE_PREFIX" "$(fmt_dur "$elapsed")" "$RESET"
  elif [ "$elapsed" -ge "$crit" ]; then
    printf '%s%s%s%s %s(%s left)%s' "$RED" "$CACHE_PREFIX" "$(fmt_dur "$elapsed")" "$RESET" \
      "$DIM" "$(fmt_dur $(( TTL - elapsed )))" "$RESET"
  elif [ "$elapsed" -ge "$warn" ]; then
    printf '%s%s%s%s' "$YELLOW" "$CACHE_PREFIX" "$(fmt_dur "$elapsed")" "$RESET"
  else
    printf '%s%s%s%s' "$GREEN" "$CACHE_PREFIX" "$(fmt_dur "$elapsed")" "$RESET"
  fi
}

# ---- assemble ---------------------------------------------------------------

out=""
IFS=',' read -r -a order <<< "$SEGMENTS"
for name in "${order[@]}"; do
  name="${name// /}"
  case "$name" in
    dir|git|model|ctx|5h|7d|cost|cache) ;;
    *) continue ;;
  esac
  part="$("seg_$name")"
  [ -n "$part" ] || continue
  if [ -n "$out" ]; then
    out="$out$DIM$SEP$RESET$part"
  else
    out="$part"
  fi
done

printf '%s' "$out"
