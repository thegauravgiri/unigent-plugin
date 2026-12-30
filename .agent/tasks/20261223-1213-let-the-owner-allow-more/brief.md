# Task brief
Project: unigent-plugin
Path: <repo>
Goal: Let the owner allow more than one working session per project, and raise the total working-session cap, through home settings. Today both limits are fixed.

Done when:
- New home setting `project-slots` (file `<home>/project-slots`): how many sessions may work at once on one project. Default 1, which behaves exactly as today. Maximum 3.
  - Each extra session runs in its own task worktree and branch, as tasks already do.
  - A project with a shared working branch (`Work` not `-`) always stays at 1, because it has one worktree. Say so when the setting is ignored for it.
- New home setting `max-working` (file `<home>/max-working`): the total working-session cap across projects. Default 2, as today. Maximum 4.
  - `l3-slots` keeps its meaning. With `project-slots` above 1, a second L3 may be on the same project, still within `l3-slots`.
- Dispatch, queue and status follow the new caps.
  - The queue message names the limit that queued the task, for example "project slots 1/1" or "working 2/2".
  - Resume, reuse of finished sessions, pause, auto-resume, watchdog, close, cleanup and the live panel handle two working sessions on one project: they track each by session and task ID, not by project alone.
  - The registry has one Session column per project. Design how a second live session is recorded (for example a sessions file in the project's home folder) and keep `unigent reg get` backwards compatible.
- Tests in `tests/e2e.sh`:
  - With `project-slots` 2: two dispatches on one project both start, and the third queues with the right message. Status, pause and close act on the right session.
  - With the default: the second dispatch queues exactly as today (negative test).
  - The shared-working-branch project stays at 1.
- Docs: `docs/spec.md` (the caps table), the README, and `templates/orchestrator.md`. In the Rules caps line, mention `project-slots` and `max-working`, set by the owner, and that the orchestrator changes them only when the owner asks.
- `claude plugin test .`, `tests/e2e.sh` and the typecheck pass. Commit on `dev`.

Context:
- The current rule is "one session per project" in the dispatch scripts (see scripts/dispatch.sh, scripts/lib.sh, and the queue logic). The caps are described in docs/spec.md, around "L3 slots".
- The owner wants <project> to run an L3 task and a queued L2 task at the same time.

Read first: the project's CLAUDE.md, docs/spec.md (caps and sessions sections), scripts/dispatch.sh, scripts/lib.sh, scripts/close.sh, scripts/pause.sh, panel/model.ts
Tools: bash, tests/e2e.sh, claude plugin test, typecheck
Helper: none, because the e2e suite checks the rules directly
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: tests/e2e.sh (about 500 checks); run the dispatch/queue subset first and the full suite once at the end.
Out of bounds:
- Do not change the owner's home settings.
- Do not push.
- Do not change the version or CHANGELOG.
- Do not stop or modify any real Claude Code session.
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
