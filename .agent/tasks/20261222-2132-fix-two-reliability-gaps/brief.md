# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Fix two reliability gaps seen on 22 Dec 2026: `unigent status` hanging, and the watchdog stopping a working session without a result.
Done when:
- Status hang. Reproduce first: in the owner's home, `unigent status` ran over 120 s once, around 20:00 on 22 Dec, while an L3 session was working and many finished sessions and worktrees were open. Find the slow step by timing each part of status: sync, cleanup of merged leftovers, git fetches, after-merge hooks, the build-run lookups via gh/az/glab, and the transcript scans. Fix it so status returns within about 10 s in that situation. Slow network work (fetch, CI lookups, cleanup) gets a timeout or moves to the background, and status prints what it skipped instead of hanging. Show before and after timings.
- Watchdog stop. Read the ledger row `2026-12-22 18:35 | 20261222-1705-redesign-the-unigent-liv | watchdog-stop | idle after its last turn`. The L3 lead (opus) was dispatched at 17:05 and stopped at 18:35 with no result.md, while its subagents may still have been running. Find why the watchdog judged it idle: for example, the lead waiting on a subagent looks idle. Fix it, so that:
  - a lead whose subagents are still working is not stopped;
  - when the watchdog does stop a session for budget or idleness, it first writes or keeps an interim result.md (Status: blocked, with what was found) and records why in the ledger.
- Negative tests in tests/e2e.sh, in a throwaway home: a status run with a fake slow fetch or CI command stays under the time limit and reports the skip; a lead with a live subagent is not stopped; a stopped session leaves a result.md.
- `bash tests/e2e.sh` and `claude plugin test .` pass.
- On a new branch from origin/main. No push.
Context: The owner noted these as gaps. Logs and the ledger are in the owner's home. Read ledger.md, but never history/ or projects/*/log.md. Rely on the plugin's own code and tests.
Read first: the project's CLAUDE.md, docs/spec.md (status, watchdog, auto-resume)
Tools: bash tests/e2e.sh, claude plugin test ., git, time
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the e2e suite; time one run first
Out of bounds: the panel UI (another task is changing it); the owner's home files other than reading the ledger; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
