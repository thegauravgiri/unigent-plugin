# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Let a project opt into one shared working branch instead of a new branch per task, and make dev mode run that branch, so the owner sees every change to unigent right away and can switch back to the live version with one command.
Done when:
- Shared branch option (generic, off by default, per project):
  - A project can be set to use one working branch, for example `unigent reg set <project> Work dev` or a project config key; pick the cleaner one.
  - When it is set, `unigent dispatch` runs every task for that project in one persistent worktree on that branch (for example `.claude/worktrees/work-dev`) instead of a new worktree and branch per task.
  - Tasks commit there in order. Each result.md still says what changed and names the branch.
  - One session per project already holds, so tasks never share the worktree at the same time. A dispatch must refuse with a clear message if the shared worktree has uncommitted changes from someone else.
  - cleanup never removes the shared worktree or branch.
- Dev mode follows it:
  - `unigent dev-mode on` points Claude Code at the shared working branch's worktree when the project has one. Otherwise it keeps today's behaviour, the local checkout.
  - `unigent dev-mode off` goes back to the live version.
  - `unigent dev-mode status` names the folder, the branch and the commit being run.
  - Changes show after a restart, or at once where CLAUDE_CODE_PLUGIN_DIR_WATCH or the plugin's own reload allows. Say which.
- Going live: `unigent release <project>` (or a documented two-command step) fast-forwards the base from the working branch. The owner pushes, or asks the orchestrator to push, and shared-branch pushes stay refused for task sessions.
- Migration for this repo, as an example, not hard-coded: create the working branch `dev` from origin/main and merge in the unmerged task branches feature/close-task-sessions and fix/status-hang-watchdog-stop (task 20261222-2132, done). Resolve conflicts and run all tests. Write the commands for the owner in handoff.md (`unigent reg set unigent-plugin Work dev`, `unigent dev-mode on`, restart) instead of changing the owner's registry yourself.
- Negative tests in e2e, in a throwaway home: two tasks dispatched one after another on a shared-branch project land on the same branch with no new task branches; a project without the option still gets a branch per task; a dirty shared worktree blocks dispatch with a message; dev-mode off restores the live copy.
- `bash tests/e2e.sh` and `claude plugin test .` pass. The README's "Changing the plugin" section and docs/spec.md describe the option.
- Work on the new `dev` branch itself. No push.
Context:
- Today `unigent dev-mode on` runs the local checkout, so task branches are not seen until the owner merges them. The owner wants every change visible at once.
- Dev mode exists in scripts/dev-mode.sh, and dispatch in scripts/dispatch.sh.
- The option is a general feature for any user. Nothing in it may be specific to one person.
Read first: the project's CLAUDE.md, README.md (Changing the plugin), docs/spec.md (dispatch, worktrees, cleanup, base branch)
Tools: bash tests/e2e.sh, claude plugin test ., git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the e2e suite
Out of bounds: the owner's registry and ~/.claude (write the commands instead); main directly; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
