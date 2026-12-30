#!/usr/bin/env bash
# Claude Code UserPromptSubmit hook — show the session's title on its tmux or Rex
# pane, as "<base> | <title>". <base> is the "<path> → ⎇ <branch> → claude" prefix
# set by fish (see ~/.config/fish/conf.d/pane_label.fish).
#
# The title is the one Claude Code already keeps in the transcript: the /rename
# title (custom-title) if there is one, else the generated one (ai-title). A new
# session's title is written shortly after its first prompt, so a detached worker
# waits for it. Running on every prompt also picks up a later /rename or resume.
#
# Always exits 0 with no stdout: a UserPromptSubmit hook's stdout is injected into
# the prompt.

# Print the session's current title, or nothing if it has none yet.
session_title() {
  local type line
  for type in custom-title ai-title; do
    line=$(grep "^{\"type\":\"$type\"" "$1" 2>/dev/null | tail -n 1)
    [ -n "$line" ] || continue
    printf '%s' "$line" | jq -r '.customTitle // .aiTitle // empty' 2>/dev/null
    return
  done
}

# ── Worker mode: wait for the title and apply it (runs detached) ──────────────
if [ "${1:-}" = "--worker" ]; then
  pane="$2"
  transcript="$3"

  for _ in {1..60}; do
    title=$(session_title "$transcript")
    [ -n "$title" ] && break
    sleep 1
  done
  [ -n "$title" ] || exit 0

  # Keep the literal " | " separator: the %%-strip finds the end of <base> by it.
  case "$pane" in
    block:*)
      base=$(rex block inspect "$pane" --json 2>/dev/null | jq -r '.block.label // empty')
      base="${base%% | *}"
      # A block fish never labelled still has Rex's default label.
      [ -n "$base" ] && [ "$base" != "shell" ] || base="claude"
      rex block rename -- "$pane" "$base | $title" >/dev/null 2>&1
      ;;
    *)
      title="${title//#[/[}" # "#[" would start a tmux style
      base=$(tmux show-options -p -t "$pane" -v @pane_label 2>/dev/null)
      base="${base%% | *}"
      # The title is italic at regular weight, lighter than the bold <cmd> segment.
      # Stripping at " | " leaves the previous separator's style token behind.
      base="${base%#\[nobold,noitalics\]}"
      tmux set-option -p -t "$pane" @pane_label "${base:-claude}#[nobold,noitalics] | #[nobold,italics]$title" 2>/dev/null
      # @pane_cmd is the bare label tmux shows for the window when this is its
      # active pane (see tmux.conf.local's window_status_format).
      tmux set-option -p -t "$pane" @pane_cmd "$title" 2>/dev/null
      tmux refresh-client -S 2>/dev/null
      ;;
  esac
  exit 0
fi

# ── Hook mode: spawn the worker ───────────────────────────────────────────────
# tmux wins when both are set: tmux inside Rex inherits the outer REX_BLOCK.
pane="${TMUX_PANE:-${REX_BLOCK:-}}"
[ -n "$pane" ] || exit 0

transcript=$(jq -r '.transcript_path // empty' 2>/dev/null)
[ -n "$transcript" ] || exit 0

nohup "$0" --worker "$pane" "$transcript" >/dev/null 2>&1 &

exit 0
