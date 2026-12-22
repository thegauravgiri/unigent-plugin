# Handoff
Goal: Let a project opt into one shared working branch, have dev mode run it, and switch back to live with one command.
Done:
- `unigent reg set <project> Work <branch>` (off by default; `-` turns it off), stored in `<home>/projects/<name>/work-branch`.
- dispatch: one locked worktree per Work project; refused when dirty; queued while the last session is paused or waiting.
- cleanup keeps that worktree and branch; push, pr and the task-session guard refuse the branch; guard denies `unigent release`.
- New `unigent release <project> [--dry-run]`: fast-forwards the base locally, pushes nothing.
- dev-mode on follows the branch; status names folder, branch, commit.
- feature/close-task-sessions and fix/status-hang-watchdog-stop merged into dev (no conflicts). origin/main was already contained.
- e2e tests, README, docs/spec.md, orchestrator rules.
Next: the owner switches this machine over (below), when no task is working. Version and CHANGELOG are unchanged.

Commands for the owner. Use this worktree's copy: the copy running now does not know `Work`.
```
W=/Users/gauravgiri/Developer/unigent-plugin/.claude/worktrees/20261222-2212-let-a-project-opt-into-o
$W/bin/unigent reg set unigent-plugin Work dev
$W/bin/unigent dev-mode on      # should print branch dev and this folder
# restart the orchestrator session (./start in the home folder)
```
Back to live: `unigent dev-mode off`, then restart. Go live: `unigent release unigent-plugin`, then `git push origin main` yourself or ask for it.

The `dev` branch is checked out in this task's worktree, so dev mode and dispatch reuse it as the shared one; do not remove it.
Optional, only after this session is closed and before the commands above, for the tidier name (then set W to the new path):
`git -C <repo> worktree unlock <this path>` (skip if not locked), then `git -C <repo> worktree move <this path> .claude/worktrees/work-dev`.

Files touched: scripts/{lib.sh,dispatch.sh,cleanup.sh,dev-mode.sh,release.sh (new),reg.py,push.sh,pr.sh,reply.sh,autoresume.sh,hooks/guard.py}, bin/unigent, templates/orchestrator.md, tests/e2e.sh, README.md, docs/spec.md, plus the two merged branches.
How to verify:
- `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (466 passed); the block "Shared working branch" holds the negative cases.
- `claude plugin test .` (84 pass).
Not verified against a real Claude Code (the suite uses a stub):
- `claude --bg --worktree <name>` opening a worktree that unigent already locked, and `claude rm` leaving it in place. Both follow the docs on worktrees, not an observed run. Check on the first two real dispatches and the first cleanup.
- `dev-mode on/off` with the real `claude plugin` commands for the new worktree path.
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- Branch name `dev`: the brief asks for it, although the generic rule bars that name for task branches.
- Side file, not a registry column: the published copy rewrites the table with its own columns and would drop it after `dev-mode off`.
- A released but unpushed branch still counts as unmerged for session cleanup (same rule as other branches: origin/<base>).
- A dirty worktree refuses the dispatch; a paused or waiting session queues it.
- Changes show after a restart or `/reload-plugins`; scripts run through `unigent` at once. `CLAUDE_CODE_PLUGIN_DIR_WATCH` covers only `--plugin-dir` and skills-directory mods (Claude Code docs). The old README line about `claude plugin update` was replaced: a local-folder plugin loads in place.
- Project setup copies that are not gitignored would make the shared worktree dirty and block the next dispatch.
Open questions:
- none
