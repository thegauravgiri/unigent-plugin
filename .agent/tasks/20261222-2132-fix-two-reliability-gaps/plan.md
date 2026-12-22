# Plan

## Status hang
Cause (from code and read-only timings): status.sh runs cleanup inline; cleanup fetches every registered
project one after another with no time limit, and `livechg list` asks the CI host once per unconfirmed
live change, one after another (15 s each). After-merge hooks (60 s) also run inline.
- New scripts/housekeeping.sh: merged scan + cleanup --auto, detached, one at a time; output kept until shown.
- status.sh waits up to 5 s for it, else says what is still running.
- cleanup.sh: fetches run in parallel, each limited to 10 s (scripts/limit.py), a timeout is reported.
- livechg list: CI lookups in parallel, limited to 4 s, a skip is reported.
- Cleanup can now overlap a dispatch: dispatch marks the task "launching", cleanup leaves that worktree alone.

## Watchdog
Cause: ledger 18:35 = dispatch 17:05 + 90 min (the budget); the lead's transcript was old because a subagent
ran 17:10-18:35, and only the lead's transcript is checked.
- A transcript under <session>/subagents/ written in the last 15 min = subagents working: do not stop.
- Before any stop: keep this turn's result.md, else write an interim one (Status: blocked, marked "Interim:");
  ledger row says why. status and auto-resume ignore the interim marker (status stays stopped, resume works).

## Tests
tests/e2e.sh negatives (slow fetch, slow CI, live subagent, interim result), before/after timing.
