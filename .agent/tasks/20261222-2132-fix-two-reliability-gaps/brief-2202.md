# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Finish the reliability task you started (same task, same worktree). The watchdog stopped you at 22:02 for running over 30 minutes, with all edits uncommitted and no result.md.
Done when:
- First, within 5 minutes: commit the work in progress on this task's branch, and write an interim result.md (Status: blocked, with what is done and what is left), so nothing is lost again.
- Then finish the original brief (brief.md in the task folder): the status hang fixed with before and after timings; the watchdog no longer stopping a lead with live subagents, and leaving a result.md when it does stop a session; negative tests in e2e.
- Run the e2e suite once at the end, not repeatedly. During work, run only the new or affected tests.
- `bash tests/e2e.sh` and `claude plugin test .` pass. Replace result.md with the final one.
Context: The uncommitted edits are in this task's worktree: README.md, docs/spec.md, scripts/autoresume.sh, cleanup.sh, dispatch.sh, hooks/hook.py, lib.sh, livechg.py, status.sh, watchdog.sh, tests/e2e.sh.
Read first: the task folder's brief.md
Tools: bash tests/e2e.sh, claude plugin test ., git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the full e2e suite; run it once at the end
Out of bounds: the panel UI; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
