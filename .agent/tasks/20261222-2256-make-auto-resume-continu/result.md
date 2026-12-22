# Task result
Status: done
Summary: Auto-resume now retries sleep and cut-off endings, runs a slot missed during sleep, and marks the project failed when nothing will be retried. I made the change on dev: a new StopFailure hook (API errors never ran the Stop hook), one pattern list, a blocked-session fix, status, docs and e2e tests.
Evidence: `bash tests/e2e.sh` in a throwaway HOME: 474 passed, 0 failed; `claude plugin test .`: 84 pass. origin/main fetched and merged (already contained).
Files changed: hooks/hooks.json, scripts/autoresume.py, scripts/autoresume.sh, scripts/hooks/hook.py, scripts/status.sh, tests/e2e.sh, README.md, docs/spec.md, templates/orchestrator.md
Branch: dev
Open questions: none
Next step: release dev (or use dev mode) so the running plugin gets the fix; nothing was pushed.
Lesson candidate: Claude Code runs StopFailure, not Stop, when an API error ends a turn, and lists that session as "blocked".
