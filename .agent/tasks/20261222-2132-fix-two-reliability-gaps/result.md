# Task result
Status: done
Summary: `status` now returns in 9-10 s instead of 291 s in a throwaway reproduction and says what it skipped. The watchdog no longer stops a lead whose subagents are working, and a session it does stop leaves an interim `result.md` and a ledger reason.
Evidence: `tests/e2e.sh` 428 passed, 0 failed; `claude plugin test .` 78 pass; origin/main merged (already up to date).
Files changed: scripts/{status,cleanup,watchdog,dispatch,autoresume,lib}.sh, scripts/{housekeeping.sh,limit.py} (new), scripts/livechg.py, scripts/hooks/hook.py, tests/e2e.sh, README.md, docs/spec.md
Branch: fix/status-hang-watchdog-stop
Open questions: A subagent that keeps writing now holds off the budget stop with no upper limit; do you want a hard ceiling (for example twice the budget)?
Next step: review and merge the branch; it takes effect on this machine after a release.
Lesson candidate: A lead waiting on a subagent writes nothing to its own transcript; check <session>/subagents/ before calling a session idle.
