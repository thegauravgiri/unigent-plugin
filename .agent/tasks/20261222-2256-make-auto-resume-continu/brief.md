# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make auto-resume continue a task session whose turn ended because the computer went to sleep, the same way it handles network errors.
Done when:
- Reproduce first. On 22 Dec at 22:22, session a66dd344 (task 20261222-2212-let-a-project-opt-into-o) ended its turn with "API Error: Your computer went to sleep mid-response. The response above may be incomplete." No auto-resume row was written to the ledger, and the registry kept Status=working while nothing ran. Find in scripts/autoresume.sh and autoresume.py and scripts/hooks/hook.py which error texts count as transient, and why this one did not.
- The sleep message, and the similar "Connection lost mid-response" seen at 19:51 the same day, count as transient. Prefer a robust match on the "mid-response" or "may be incomplete" family, plus a list in one place, over one exact string.
- Retries after a sleep may also be delayed until the machine is awake. A wake missed during sleep must still run once on wake: check how the timers are scheduled and make sure a missed slot is not skipped for good.
- When retries give up, or the error is not transient, the registry must not stay "working" with nothing running. Set failed, with a ledger reason, so the panel and status do not show a ghost "running".
- Negative tests in e2e: a sleep-error ending triggers an auto-resume row; a non-transient error does not; a missed retry slot runs on the next check; give-up sets failed.
- `bash tests/e2e.sh` passes (run once at the end; affected tests while working).
- Branch: work on `dev` if the shared-branch option from task 20261222-2212 is in place for this project; otherwise a new branch from dev. No push.
Context: Ledger rows to compare: 2026-12-22 19:51 (connection lost) and 22:22 (sleep). The ledger is in the owner's home; read only ledger.md, never history/ or projects/*/log.md.
Read first: the project's CLAUDE.md, docs/spec.md (auto-resume)
Tools: bash tests/e2e.sh, git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the e2e suite; run it once at the end
Out of bounds: the panel UI; the owner's auto-resume setting; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
