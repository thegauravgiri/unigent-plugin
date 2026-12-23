# Handoff
Goal: Close stale sessions without error, add a task detail view to the live panel, and stop long names being cut at the pane's width.
Done:
- `close.sh`: on a failed `claude stop`, `session_gone` (lib.sh) checks for a process; none: `already stopped (stale entry): <id>`, ledger `closed`, exit 0. The panel toasts that line.
- Task detail: the existing task detail now holds ids, level, status, started, updated, waiting question, brief Goal and Done when, result status and summary, and every lead session and subagent; its close button is unchanged. Open with `d` or the footer's `[details]` while a task row is selected; Esc, Backspace or `b` back.
- Follow-up (owner): every tree row is one line, long names cut with `…` to keep columns aligned; wrapping is only in the detail view.
- `PANE_COLUMNS` 100 -> 500, so only Claude Code's ceiling limits the opening width. README and docs/spec.md updated.
- Fetched and merged origin/main (already up to date); checks run after it.
- Follow-up (owner): the task detail lists model/effort per agent and subagent, and an agent's own detail has a MODEL row. Read from the newest reply in each transcript (`model`, `effort` fields), so it is what ran, not what dispatch planned; `-`/`unknown` when not written there. The peek view does not show it.
- Follow-up (owner): 0.3.5 prepared on dev. The CHANGELOG entry was written from the commit list and task results; `unigent release --dry-run` was not run (the guard reserves it for the owner and orchestrator). marketplace.json records no version. The validate warnings are its notes about the marketplace folder and the hooks module.
Next: release, push main, `claude plugin update unigent@unigent`; then `/reload-plugins`, then drag the pane wider once (see below).
Files touched: scripts/close.sh, scripts/lib.sh, panel/model.ts, panel/register.tsx, panel/types/index.d.ts, panel/tests/{details,home,render}.test.tsx, tests/e2e.sh, README.md, docs/spec.md
How to verify: `claude plugin test .`; `bin/unigent typecheck`; `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`. Negative tests: the two "negative: close:" checks (stop fails while a process runs, by pid or by session id).
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- Pane width, what was found (Claude Code 2.1.356):
  - The API types say a docked pane opens at most 45% of the terminal, and a dragged or keyed width is kept and wins over the request.
  - Measured with a throwaway plugin in a pseudo-terminal: dragging reached 90 columns at 200 and 105 at 235 (45%), while asking for 100. At 300 a request for 999 gave 135. So our request does not limit dragging.
  - The kept width is one value for all panes (`pluginPanes.dockColumns` in `~/.claude.json`). Yours was 82, which is 35% of a 235-column terminal. Why your drag stops there was not reproduced.
- Side effect of that measurement: it overwrote your kept width. I set it back to 82 and removed the probe plugin's entries from `~/.claude.json`. 82 is inferred from the first probe's width before any drag; there was no backup to confirm it.
- `[details]` is in the footer next to `close task`, not on the row, so rows stay one line and aligned. Enter on a task row still folds it.
- Anything that cannot be seen (`ps` unreadable, session not listed) counts as running, so the stop failure stays loud. On Git Bash `ps -A -o` is not available, so stale entries still fail there.
Limits:
- A stale entry stays in `claude agents` after "closing", so it is still listed as closeable; `close --finished` records it again each time. Removing it would need `claude rm`, which this command never does.
- Names and notes are cut with `…`; the detail shows the text whole. Ledger, Queue and Questions tabs are unchanged.
- The panel was checked by its tests and drawn frames, not watched in your live session.
Open questions:
- none
