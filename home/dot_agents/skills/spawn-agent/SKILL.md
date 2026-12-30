---
name: spawn-agent
description: Launch a coding agent in a Rex pane, on this Mac or another Rex host, with an optional task or handoff file. Also used by handoff-and-continue.
argument-hint: "[directory] [task or handoff path]"
---

# Spawn an agent

Use the `rex` CLI. For anything not covered here, read the **rex** skill or
`rex skill show`.

1. Launch the same CLI that runs this session, in the requested directory or
   else the current one. For Claude Code, launch with the fish alias that
   matches this session's model: `cldo` for Opus, `cldf` for Fable; if
   `$CLAUDE_ACCOUNT` is `secondary`, use `cldo-2` or `cldf-2`. For any other
   model, ask. These aliases skip permission prompts; the user has authorized
   that for spawned agents. Pass prompt and name options after the alias. For
   other CLIs, read the installed CLI's help to establish its fresh-session
   command and initial-prompt options, report unsupported settings instead of
   guessing flags, and preserve requested model and permission settings;
   otherwise use CLI defaults. Launching alone does not authorize a
   permissions bypass there. Set a session name with the CLI's
   session-name option, such as `--name`: use the name the caller gives, or
   else a short name for the task. If the CLI has no such option, report that
   the CLI names the session itself.
2. Put a long task in a new file `~/artifacts/YYYY-MM-DD-<task-slug>-task.md`,
   or use the supplied handoff file. Pass a short, one-line prompt with its
   absolute path. Quote shell arguments; keep task text out of shell code.
3. Choose the pane the agent runs in, and save its full block ID:
   - When the caller supplies a Rex session made for this task, use its single
     pane that sits at an idle shell prompt, so no leftover shell remains.
   - Otherwise split the caller's `$REX_BLOCK`, or a pane the user named, side
     by side without changing focus. The new block is `.block_ids[0]`:
     `rex split -b "$REX_BLOCK" --split=right --focus=false -c "$directory" --json`.
     If neither pane exists, ask for a target. If the split fails, report the
     error rather than opening a tab or session instead.

   When the caller names another host, put `-S HOST` before every `rex`
   subcommand and `-s SESSION` after it. `$REX_BLOCK` means nothing there, so
   that host needs a supplied session. Files named in the prompt must already
   exist on that host. If its fish lacks the function behind `cldo` or `cldf`
   (dotfiles not fully applied there), launch the equivalent
   `claude --dangerously-skip-permissions --model opus` or `--model fable`, and
   report it. The `-2` aliases have no equivalent; ask.
4. Launch from the pane's shell, not as the pane's own program: the aliases are
   fish functions, and the shell must survive the agent's exit. Capture the
   pane until its prompt shows, and check that it is in the right directory (a
   missing `-c` directory falls back to home without an error). Then send the
   quoted command with one leading space, so shell history skips it:
   `rex send -b "$block" " $launch_command" && rex send-key -b "$block" enter`.
5. Check startup for up to two minutes with
   `rex capture -b "$block" --trim | tail -n 40`, with waits of at most ten
   seconds. Require a task-specific response or the caller's acknowledgement
   file. For an empty session, require a ready input prompt. An echoed command
   is not evidence of startup. Report unresolved trust, authentication or
   approval prompts.
6. Return the block ID, host if remote, directory, settings, and observed
   result. On failure or timeout, retain the pane and prompt file. Inspect that
   pane before retrying; do not launch a duplicate.

If remote control was requested, discover its support from the installed CLI,
enable it, and return the link. Report when it is unsupported.
