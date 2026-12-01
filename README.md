# claude-status-line

A [Claude Code](https://claude.com/claude-code) status line that shows how long it's been since your last API activity, so you can tell at a glance whether the prompt cache is still warm.

```
cache 1:12                 ← green: cache is warm
cache 3:20                 ← yellow: getting close
cache 4:20 (0:40 left)     ← red: send something soon
cache 6:40 expired         ← red: next message re-reads full context
```

Claude Code's prompt cache expires after about 5 minutes of inactivity. When it does, your next message is billed and processed as a full, uncached context read — slower and more expensive on long sessions. This timer makes that visible.

## Install

```bash
git clone https://github.com/michael-muir/claude-status-line.git
cd claude-status-line
./install.sh
```

Then restart Claude Code (or run `/hooks`). The timer appears after your first message.

The installer copies two scripts to `~/.claude/`, backs up `~/.claude/settings.json`, and adds:

- `statusLine` → `~/.claude/cache-timer.sh`
- `UserPromptSubmit` and `PostToolUse` hooks → `~/.claude/cache-timer-stamp.sh`

It's idempotent — running it again won't duplicate hooks — and leaves your other settings and hooks alone. Requires `jq` for install (the status line itself works without it).

**Status line only (no hooks):** `./install.sh --no-hooks`. The timer then uses the session transcript's modification time, which needs zero configuration and is close enough for most people.

**Uninstall:** `./uninstall.sh`

## Manual setup

Copy `cache-timer.sh` (and optionally `cache-timer-stamp.sh`) into `~/.claude/`, `chmod +x` them, and add to `~/.claude/settings.json`:

```json
{
  "statusLine": { "type": "command", "command": "~/.claude/cache-timer.sh", "padding": 0 },
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "~/.claude/cache-timer-stamp.sh" }] }],
    "PostToolUse":      [{ "hooks": [{ "type": "command", "command": "~/.claude/cache-timer-stamp.sh" }] }]
  }
}
```

Don't mark the `PostToolUse` hook `async: true` — it causes a notification on every tool call.

## Configuration

Set these as environment variables (e.g. in your shell profile, or inline in the `statusLine.command`):

| Variable | Default | Meaning |
|---|---|---|
| `CACHE_TIMER_TTL` | `300` | Cache lifetime in seconds. Use `3600` if you're on the 1-hour cache. Color thresholds scale with it (yellow at 60%, red at 80%). |
| `CACHE_TIMER_PREFIX` | `cache ` | Text shown before the timer. Set to `""` for just the time, or e.g. `"⏱ "`. |
| `CACHE_TIMER_PLAIN` | `0` | `1` disables ANSI colors. |
| `CACHE_TIMER_DIR` | `~/.claude/cache-timer` | Where the hook writes per-session timestamps. |

Example: `"command": "CACHE_TIMER_TTL=3600 ~/.claude/cache-timer.sh"`

## Combining with an existing status line

Call the timer from your own status line script and pass the same stdin through:

```bash
#!/usr/bin/env bash
input="$(cat)"
model="$(printf '%s' "$input" | jq -r '.model.display_name')"
timer="$(printf '%s' "$input" | ~/.claude/cache-timer.sh)"
printf '%s  %s' "$model" "$timer"
```

## How it works

Claude Code pipes a JSON payload (including `session_id` and `transcript_path`) to the status line command. The script looks for the last activity time in this order:

1. **Hook stamp** — `~/.claude/cache-timer/<session_id>`, written on every prompt and tool call. Most precise.
2. **Transcript mtime** — the session's `.jsonl` transcript is written on every turn, so its modification time is a good zero-config proxy.

Because everything is keyed by `session_id`, multiple sessions in the same directory don't interfere with each other. Stamp files older than 7 days are cleaned up automatically.

## Limitations

- The cache lives on Anthropic's servers; this is a client-side estimate, not a readout of actual cache state.
- Context compaction (`/compact` or auto-compact) can invalidate the cache without the timer knowing.
- The status line refreshes when Claude Code redraws it (on activity), so while you're idle the displayed time may lag until the next redraw.

## License

MIT — see [LICENSE](LICENSE).
