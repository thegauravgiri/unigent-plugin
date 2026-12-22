# Plan
1. Facts for the helpers (facts.md). Baseline: `claude plugin test .` 27 pass in 1.3 s; tsc is not installed here.
2. Designer: 2 or 3 text mock-ups in mockups.md. Lead picks one, reasons in decision.md.
3. Builder, in its own worktree: panel/register.tsx, panel/types, panel/tests. Lead merges. Title: reuse the paused gradient (hsl, titleColour, narrow fallback), it is sound.
4. Verifier reviews the rendered frames at 44, 70 and 100 columns for all six tabs, detail views, empty states, 80 ledger rows at 44 columns: critique-1.md. Fix, then critique-2.md. At most 2 rounds.
5. Merge origin/main, rerun checks, result.md and handoff.md. No push, no version bump (not a release).
Risk: keys taken from an answer field. The list view has no Input; only the detail view does, and there only Esc is taken.
Design system: no design-system files or preference in this repo; the Proshore plugin on this machine holds only a manifest. The panel's terminal look is kept, and the owner is asked in the result.

# Resumed 19:41 (brief-1940.md)
The builder's uncommitted work is copied onto this branch: 40 pass, 5 fail, and there are no tests yet for keys, selection, Enter/Esc or the queue row. Next: fix and finish the tests, write a first result.md, one verifier review, fixes, final result. result.md is due by 20:20.
Finished: both review rounds done, result.md and handoff.md written.
