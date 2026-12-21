# Handoff
Goal: Finished sessions no longer block new work; two L3 tasks may run on different projects.
Done:
- dispatch reuses a finished (result done or failed), open, idle session at once. `reuse-idle-minutes` is now optional: unset = no wait; a number = the old wait (so the owner can keep 5). Working, waiting, paused sessions untouched.
- dispatch (and --dry-run) prints the long-running descendant processes of the session it stops (name and pid only, 60 s minimum age, UNIGENT_CHILD_MIN_SECONDS for tests); README, spec, orchestrator rules and CHANGELOG warn that they stop too.
- `l3-slots` home setting (default 1, max 2, bad value = 1). Different projects is already guaranteed by one-session-per-project; the working cap of 2 still applies.
- Tests: 10 new check lines (default immediate reuse, failed result, set wait holds, 5 for l3-slots, 2 for child processes); the old "idle under N minutes queues" check became a negative test that sets `reuse-idle-minutes` explicitly. Suite: about 319 -> 329 passes, 0 failures (earlier baseline output was not kept, so the "before" figure is derived).
- Merged feature/auto-resume-network-errors (stacked fixes; it could not fast-forward once my edits existed, so a merge commit) and origin/main is contained.
Decisions:
- The brief says the minutes still apply to "idle but not finished" sessions, but today those are never stopped at all. I kept that (unfinished sessions are never stopped) and made the minutes setting apply to finished ones only when set explicitly. This changes the default for existing homes without the file: reuse is now immediate, as the brief requires.
- "failed" needs a result.md with Status failed and a session whose state is not failed (a crashed process has no pid and cannot be reused anyway).
Files touched: scripts/lib.sh, scripts/dispatch.sh, tests/e2e.sh, README.md, docs/spec.md, templates/orchestrator.md, CHANGELOG.md
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (about 5 min); negative: set `5` in reuse-idle-minutes and a 2-minute idle finished session still queues as "project busy".
Open questions: none
