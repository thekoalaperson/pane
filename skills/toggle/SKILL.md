---
name: toggle
description: Open or close the live usage pane for the current Claude Code or Antigravity (agy) session. Use when the side pane isn't open and you want to start it mid-session, or to close it.
disable-model-invocation: true
allowed-tools: Bash
---

Toggling the usage pane for this session.

!`"$CLAUDE_SKILL_DIR/../../bin/open-now.sh"`

If your host does not run inline `!` commands (e.g. Antigravity CLI), run `bin/open-now.sh` from this plugin's root directory (passing the current conversation ID as the first argument if known) and report its one-line output.
