# Task brief
Project: unigent-plugin
Path: <repo>
Goal: A project can keep everything unigent makes out of its git history (a "shared" project, where other people work on the same repo): task records, unigent-only docs and lint/ignore tweaks stay on the owner's machine, and commits and pull requests show only the work itself.
Done when:
- New registry setting per project, for example `unigent reg set <project> Records local|commit` (default `commit`, today's behaviour; onboarding asks nothing new). Owner's report: in <project>, a team repo, the pull request carried 368 `.agent/tasks/` files, two task plan docs in `docs/analysis/`, and an `.agent/**` line added to `eslint.config.mjs`; none of that should reach the team.
- With `Records local`:
  - Task sessions write their task files (brief copy, plan, research, verify, result, handoff, branch.txt, scripts) only in the task home outside the repo (`<git common dir>/unigent/tasks/<id>/`, which `task_home` already uses), never under `.agent/tasks/` in the worktree, and never commit them. Dispatch's WORKSPACE text for this mode says so plainly, and also: do not commit planning/analysis docs that only serve the task, and do not change ignore or lint config just to hide unigent files.
  - `.agent/` is added to the clone's `info/exclude` (local, never `.gitignore`), as a safety net.
  - Everything that reads records (status, result/handoff lookup, hooks, cleanup, after-merge, lessons, `unigent home`) still works from the task home. Check every reader of `.agent/tasks` (dispatch.sh, lib.sh, close.sh, cleanup.sh, onboard.sh, hooks/hook.py, panel) and adapt.
  - A guard: before a task session commits, staged paths under `.agent/` are refused (for example in the existing PreToolUse guard for `git commit` / `git add`), with a clear message.
- `Records commit` projects behave exactly as now (tests prove it).
- Docs: spec.md and templates/orchestrator.md describe the setting in one short paragraph each (onboarding line 3 and the Knowledge/records parts).
- Tests for both modes, including the guard refusing a staged `.agent/` file in local mode; the existing test suites pass.
- Commit on the shared working branch as usual; no release, no push.
Context: `task_home` in `scripts/lib.sh` (~line 136) already prefers `<git common dir>/unigent/tasks/<id>`; dispatch's WORKSPACE strings ~lines 396-404 tell sessions to create and commit `.agent/tasks/<id>/`; `onboard.sh` `exclude_file` writes `info/exclude`.
Read first: the project's CLAUDE.md
Tools: the project's test commands
Helper: none, because it is one contained setting across known scripts.
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: no change to other projects' repos; no owner preferences; no release; no push.
Needs owner approval for: push, deploy, delete, release
Final message: use the task result format
