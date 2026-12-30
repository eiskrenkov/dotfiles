---
name: handoff-and-continue-m1
description: Hand off the current task to a fresh agent on the M1 MacBook, in a new Rex session there. Use when the user wants the work to continue on the M1 instead of this Mac.
argument-hint: "[next task]"
---

# Hand off and continue on the M1

Run **handoff-and-continue** (read `~/.agents/skills/handoff-and-continue/SKILL.md`)
with the changes below. The M1 is the Rex host `M1`. Invoking this skill
authorizes copying the task's files there; it does not authorize a commit or
push.

**Before step 1.** Run `rex hosts check --json`. If `M1` does not answer, or
this Mac is itself the M1, say so and stop. Never fall back to a local agent.

**After the handoff document is written (step 2), before launching:**

1. Create the session, named for the task in two to four hyphenated words, in
   the same absolute directory. Save `.session_id` and
   `.initial_windows[0].block_ids[0]`:
   `rex -S M1 new <task-slug> -c "$directory" --json`.
   Capture the pane and check its directory. If the directory is missing on the
   M1, ask the user; do not clone.
2. Move the code. For each Git repository the task changed, run:
   `~/.agents/skills/handoff-and-continue-m1/scripts/send-worktree.sh M1 "$session" "$repo" <task-slug> [path...]`.
   It carries the branch, unpushed commits and uncommitted files, with no
   commit on the branch and no push. Uncommitted files arrive unstaged. Pass
   paths, relative to the repository root, whenever the tree also holds other
   sessions' work; with no paths it sends every uncommitted file. It refuses
   if the M1's checkout is dirty or has commits this Mac lacks. Report a
   refusal and ask; never stash, reset or discard anything on the M1.
3. Complete the handoff document with what does not travel: gitignored files
   such as `.env`, installed dependencies, running processes, local databases,
   and this Mac's agent memory. State that the work now runs on the M1.
4. Copy the document, and any local artifact it references, to the same path:
   `rex -S M1 run -s "$session" --focus=false --wait -- mkdir -p "$HOME/artifacts"`,
   then `rex cp -s "$session" "$handoff_file" M1:artifacts/`.

**Step 3.** Give **spawn-agent** the host `M1`, the session and its block ID.
The agent starts in that session's shell; do not split a local pane.

**Step 4.** The acknowledgement file is on the M1. Poll for it with
`rex cp -s "$session" "M1:artifacts/<ack-file-name>" "$HOME/artifacts/"`, which
fails until it exists. On success, also report the host and Rex session name,
and that this Mac still holds its old copy of the changes, which must not be
edited in parallel.

**Step 5.** On failure, keep the M1 session.
