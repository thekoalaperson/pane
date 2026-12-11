#!/usr/bin/env bash
# SessionStart hook: open a side pane with a live usage readout scoped to THIS
# Claude Code session (herdr, tmux, Orca, WezTerm, or iTerm2), and remember it so
# we can close it on exit.
#
# Config (env vars, all optional):
#   PANE_POLL   seconds between cheap file-change checks (default 3)
#   PANE_SPLIT  "vertically" (side-by-side) or "horizontally" (default vertically)
#   PANE_SIZE   percent of the terminal the pane takes, 5-90 (default 25) -- the
#              main Claude session keeps the rest (a 3:1 split by default).
#              Not honoured on Orca, whose split is always 50/50 (no size flag).
#
# Notes:
#  - On iTerm2, the first run triggers a one-time macOS Automation prompt.
#  - Prints to stdout only when ccusage is missing, and then only a structured
#    SessionStart JSON object (additionalContext) -- never raw text.

here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../lib/common.sh"

input="$(cat)"

# Support both Claude Code (snake_case) and Antigravity CLI (camelCase) hook payloads.
sid="$(printf '%s' "$input"   | pane_json_field session_id)"
trans="$(printf '%s' "$input" | pane_json_field transcript_path)"
event="$(printf '%s' "$input" | pane_json_field hookEventName)"
is_agy=0
if [ -z "$sid" ]; then
  sid="$(printf '%s' "$input" | pane_json_field conversationId)"
  [ -n "$sid" ] && is_agy=1
fi
if [ -z "$trans" ]; then
  trans="$(printf '%s' "$input" | pane_json_field transcriptPath)"
fi

# Antigravity parses hook stdout strictly as protojson: always emit `{}` on
# early no-op exits so it never logs a deserialization error.
agy_noop() { [ "$is_agy" = 1 ] && printf '{}\n'; exit 0; }

# Antigravity fires SessionStart only on brand-new conversations, not on
# `agy -c` / `agy -r` resumes. PreInvocation fills that gap, but fires on every
# model call — so make it a ~2ms no-op on mid-turn tool calls (invocationNum>0)
# and on any turn after we have already handled the current agy PID (which also
# ensures `/pane:toggle` closing the pane stays closed for this agy process).
if [ "$is_agy" = 1 ] && [ "$event" = "PreInvocation" ]; then
  if printf '%s' "$input" | grep -qE '"invocationNum"[[:space:]]*:[[:space:]]*[1-9]'; then
    agy_noop
  fi
  pidfile="$(pane_state_dir)/$sid.pid"
  owner="$(pane_owner_pid 2>/dev/null || true)"
  stamp="${owner:-unknown}"
  if [ -f "$pidfile" ] && [ "$(cat "$pidfile" 2>/dev/null)" = "$stamp" ]; then
    agy_noop
  fi
fi

pane_fix_path                 # put Homebrew/npm (tmux, wezterm, ccusage) on PATH FIRST
pane_is_supported || agy_noop # no-op unless herdr/tmux/Orca/WezTerm/iTerm2 is active

# Never open a pane for an agent. Teammates are full sessions — own session id,
# own transcript, own SessionStart — so without this every teammate a session
# spawns gets its own monitor pane, on top of the one the human already has.
# Their spend is already attributed to the parent session's panel, which is
# where the user actually wants to see it.
pane_is_agent_session "$trans" && agy_noop

# Record that this agy process has been handled before opening, so subsequent
# PreInvocation calls in the same agy process exit immediately above.
if [ "$is_agy" = 1 ] && [ -n "$sid" ]; then
  owner="${owner:-$(pane_owner_pid 2>/dev/null || true)}"
  printf '%s\n' "${owner:-unknown}" > "$(pane_state_dir)/$sid.pid" 2>/dev/null || true
fi

# Open the pane. When the panel can't run, the pane itself shows the fix and
# turns into a shell, so this is still useful.
pane_open "$sid" "$trans" auto

# Backstop: if the panel genuinely can't run, also surface it *through the agent*
# so the failure isn't silent when the user isn't looking at the pane. Emitted
# ONLY when actually broken (normal sessions emit no context -> zero context cost).
if ! pane_python >/dev/null 2>&1 && ! pane_ccusage >/dev/null 2>&1; then
  note="$(pane_no_source_msg oneline) After installing, start a fresh session or run /pane:toggle."
  if [ "$is_agy" = 1 ]; then
    printf '{"injectSteps":[{"systemMessage":{"systemMessage":%s}}]}\n' "$(pane_json_quote "$note")"
  else
    printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":%s}}\n' "$(pane_json_quote "$note")"
  fi
  exit 0
fi
[ "$is_agy" = 1 ] && printf '{}\n'
exit 0
