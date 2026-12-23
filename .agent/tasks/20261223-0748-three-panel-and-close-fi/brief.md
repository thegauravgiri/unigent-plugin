# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Three panel and close fixes in one run, committed on the shared `dev` branch: (1) closing a stale session no longer fails, (2) the live panel gets a task detail view, (3) the pane can be made wide enough to read task text, or the panel fits the width it gets.

Done when:
1. Stale session close.
   - Reproduce first. `claude agents --json` can list a background session (for example `"state": "blocked"`) that has no running process. `claude stop <id>` then exits 1 with "couldn't confirm <id> was stopped — the background service may be restarting".
   - Today `scripts/close.sh` lists such a session as closeable (`yes`). Closing it dies with "claude stop <id> failed", and the panel's Close button shows a failure.
   - Fix: when `claude stop` fails and the session has no live process (check by session id with `ps` or the means `session_children` uses), treat it as already stopped. Print "already stopped (stale entry): <id>", record it in the ledger, and exit 0. The panel shows that message, not an error.
   - A real stop failure on a session that IS running still fails loudly (negative test).
   - Cover both cases in `tests/e2e.sh` with the stub `claude`.
2. Task detail view in the live panel (`panel/register.tsx`, `panel/model.ts`).
   - Each task row under a project in the Projects view has a details control. Use a key on the selected row (for example Enter or `d`), plus a clickable `[details]` marker if the panel supports mouse clicks; match the existing key conventions.
   - It opens a detail view showing:
     - task ID, level, status, started and updated times;
     - the brief's Goal and Done-when (read from the task folder's brief, trimmed and wrapped to the pane width, never cut mid-line without an ellipsis);
     - the latest result.md summary and Status when present, and any waiting question;
     - every agent session on that task (lead and subagents) with its state.
   - Esc or Backspace returns to the tree with the same row selected.
   - Do not add a separate Tasks tab; the owner removed repeated views earlier and wants "more in less".
3. Pane width.
   - The owner drags the pane wider but it stops at about 35% of the terminal, so long task names are cut off.
   - Find out what caps it: the `PaneOpenArgs.columns` request, our own code, or the Claude Code host. Raise or remove any cap that is ours.
   - If the host caps it, say so in result.md with the evidence, and make sure the tree and the detail view wrap text (task names on a second indented line) instead of truncating, so nothing important is hidden at about 35% width.
4. Checks:
   - `claude plugin test .` passes, with new tests for the detail view model, wrapping and stale-close message;
   - `tests/e2e.sh` passes;
   - the typecheck (`unigent typecheck` or the repo's typecheck script) is clean.

Context:
- The owner hit bug 1 on mcm-recruitment session 14c29bc3: a lead from an earlier task with no process left. `claude agents` still lists it as `blocked`. Do not touch that real session; reproduce with the stub.
- Dev mode loads the plugin from the `dev` worktree, so the owner sees changes after `/reload-plugins`.

Read first: the project's CLAUDE.md, scripts/close.sh, scripts/lib.sh (session_children, agents_json), panel/register.tsx, panel/model.ts, tests/e2e.sh, docs/spec.md (panel section)
Tools: bash, claude plugin test, tests/e2e.sh, typecheck
Helper: none, because this is one module with clear checks
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: tests/e2e.sh is the slowest step (about 500 checks); run the close-related subset first, the full suite once at the end.
Out of bounds:
- Do not push.
- Do not create a new branch; commit on `dev`.
- Do not change the version or CHANGELOG.
- Do not stop or modify any real Claude Code session.
- Do not add owner-specific preferences to plugin code.
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
