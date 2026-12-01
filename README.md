# claude-status-line

A [Claude Code](https://claude.com/claude-code) status line showing your directory, git branch, model, remaining context, rate limits, session cost, and a prompt cache timer with color-coded warnings.

```
~/code/app · main · Opus 5.5 · ctx ━━━━━━┄┄┄┄ 64% · 5h:72% · 7d:90% · $0.42 · cache 1:12
```

| Segment | Shows | Colors |
|---|---|---|
| `dir` | Working directory, with `$HOME` shortened to `~` | cyan |
| `git` | Current branch (short commit hash when detached) | green |
| `model` | Model display name | bold purple |
| `ctx` | Context window remaining, with a 10-cell progress bar | green ≥ 50% · yellow 21–49% · red ≤ 20% |
| `5h` | 5-hour rate limit remaining | same as `ctx` |
| `7d` | 7-day rate limit remaining | same as `ctx` |
| `cost` | Session cost in USD (hidden while $0.00) | dim |
| `cache` | Time since last API activity | green → yellow (60% of TTL) → red (80%) → `expired` |

Segments with nothing to show (not a git repo, no rate-limit data on your plan, a brand-new session) are simply left out.

### Why the cache timer?

Claude Code's prompt cache expires after about 5 minutes of inactivity. When it does, your next message is processed as a full, uncached context read — slower and more expensive on long sessions. The timer makes that visible:

```
cache 1:12                 ← warm
cache 3:20                 ← getting close
cache 4:20 (0:40 left)     ← send something soon
cache 6:40 expired         ← next message re-reads full context
```

## Install

```bash
git clone https://github.com/michael-muir/claude-status-line.git
cd claude-status-line
./install.sh
```

Then restart Claude Code (or run `/hooks`).

The installer copies the scripts into `~/.claude/claude-status-line/` (so it never overwrites a status line script of your own), backs up `~/.claude/settings.json`, and adds:

- `statusLine` → `~/.claude/claude-status-line/statusline.sh`
- `UserPromptSubmit` and `PostToolUse` hooks → `~/.claude/claude-status-line/statusline-stamp.sh` (makes the cache timer precise)

It's idempotent and leaves your other settings and hooks alone. `jq` is needed to install; the status line itself runs without it.

**Without hooks:** `./install.sh --no-hooks` — the cache timer then uses the session transcript's modification time, which is close enough for most people.

**Uninstall:** `./uninstall.sh`

## Configuration

Set environment variables in your shell profile, or inline in the `statusLine.command` in `~/.claude/settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "STATUSLINE_SEGMENTS=dir,git,cache CACHE_TIMER_TTL=3600 ~/.claude/claude-status-line/statusline.sh"
}
```

| Variable | Default | Meaning |
|---|---|---|
| `STATUSLINE_SEGMENTS` | `dir,git,model,ctx,5h,7d,cost,cache` | Which segments to show, in order. |
| `STATUSLINE_SEP` | ` · ` | Separator between segments (shown dimmed). |
| `STATUSLINE_ICONS` | `0` | `1` swaps text labels for [Nerd Font](https://www.nerdfonts.com) icons (branch, chip, clock, dollar). Needs a Nerd Font in your terminal. |
| `STATUSLINE_CTX_BAR` | `1` | `0` hides the context progress bar. |
| `STATUSLINE_PLAIN` | `0` | `1` disables colors. |
| `CACHE_TIMER_TTL` | `300` | Cache lifetime in seconds. Use `3600` on the 1-hour cache; color thresholds scale with it. |
| `CACHE_TIMER_PREFIX` | `cache ` | Text before the timer. |
| `CACHE_TIMER_DIR` | `~/.claude/cache-timer` | Where the hook writes per-session timestamps. |

## How it works

Claude Code pipes a JSON payload to the status line command on every redraw. The script reads `workspace.current_dir`, `model.display_name`, `context_window.remaining_percentage`, `rate_limits.five_hour` / `seven_day.used_percentage`, `cost.total_cost_usd`, `session_id` and `transcript_path` from it. It uses `jq` when available; without `jq` it falls back to a simple text match and skips the rate-limit segments, whose field names aren't unique. It runs on the bash 3.2 that ships with macOS.

- **Rate limits** are reported by Claude Code as % used; they're shown as % remaining so they read the same way as `ctx`.
- **Git** is queried with `GIT_OPTIONAL_LOCKS=0` so rendering the prompt never takes a lock on your repo.
- **Cache timer** looks for a per-session timestamp written by the hooks, falling back to the transcript's modification time. Everything is keyed by `session_id`, so multiple sessions in the same directory don't interfere. Stamps older than 7 days are cleaned up automatically.

## Limitations

- The prompt cache lives on Anthropic's servers; the timer is a client-side estimate, not a readout of actual cache state.
- Context compaction (`/compact` or auto-compact) can invalidate the cache without the timer knowing.
- The status line redraws on activity, so while you're idle the displayed time may lag until the next redraw.
- Don't mark the `PostToolUse` hook `async: true` — it causes a notification on every tool call.

## License

MIT — see [LICENSE](LICENSE).
