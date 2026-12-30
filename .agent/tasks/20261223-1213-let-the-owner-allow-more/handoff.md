# Handoff
Goal: Let the owner allow more than one working session per project and raise the total cap, through home settings.
Done:
- `project-slots` (1-3, default 1) and `max-working` (1-4, default 2); any other value means the default, as `l3-slots` does.
- Registry row = latest dispatched session; other open ones in `projects/<name>/sessions`. `reg get` unchanged; new `reg records|sessions|sget|sset|park|drop`.
- Dispatch, queue, status, hooks, watchdog, auto-resume, pause, reply, resume, close, cleanup, reuse, questions, approve and the live panel act per session/task ID.
- Shared working branch (and a repo with no commit, or a non-git folder) stays at 1; dispatch says why.
- Docs (spec, README, orchestrator rules, help), e2e checks and one panel test. Fetched and merged origin/main before the last full run.
Next: review, `unigent release`, plugin update; then put `2` in `<home>/project-slots` for the <project> case.
Files touched: scripts/{reg.py,lib.sh,dispatch.sh,status.sh,pause.sh,reply.sh,close.sh,cleanup.sh,watchdog.sh,autoresume.sh,questions.py,approve.py}, scripts/hooks/hook.py, panel/{model.ts,register.tsx,types/index.d.ts,tests/home.test.tsx}, bin/unigent, docs/spec.md, README.md, templates/orchestrator.md, tests/e2e.sh
How to verify: `claude plugin test .`; `bin/unigent typecheck`; `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (about 15 minutes). Negative: "negative: slots: default: second dispatch queues as before", "negative: slots: a shared working branch stays at 1".
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- A session waiting on an open prompt holds its project slot (as today with 1) but not a `max-working` slot (as today).
- Default queue reason keeps its start, `project busy: session X is still running`, and now ends `(project slots 1/1)` instead of `(one session per project)`: the brief asked both for unchanged behaviour and for the limit to be named. The total cap reads `concurrency cap: working N/M (max-working)`.
- Order of checks is unchanged, so with both limits full the total cap is the one named.
- With 1 slot nothing is recorded beside the row, so the default behaves as before.
- When several sessions fit a command and none is named, it refuses and lists them; it never picks.
- `unigent approve <project>` with two waiting tasks now requires the task ID, so the wrong one is not signed.
- Watchdog and auto-resume files are now per session (`<project>.<session>.pid|due`). A retry pending at the moment of the update is not picked up by the new version.
Limits:
- Tested with the stub `claude` only, not with two real sessions.
- The registry table and the panel's project row show one session; status prints `also open on …` for the rest.
- `unigent push`, `pr` and `home` follow the latest dispatched task; name the branch for the older one.
- Two branches of one project can conflict at merge time.
- An older unigent copy ignores the sessions file.
- `reply` resuming a session does not check the caps (unchanged).
Open questions:
- none
