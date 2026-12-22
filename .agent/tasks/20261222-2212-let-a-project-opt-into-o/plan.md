# Plan
Branch: `dev` (named by the brief, although the generic naming rule forbids it for task branches).
1. Merge feature/close-task-sessions and fix/status-hang-watchdog-stop into dev; run tests.
2. Option: `unigent reg set <project> Work <branch>`, stored in <home>/projects/<name>/work-branch, not a
   registry column (the published version rewrites the table and would drop the column after dev-mode off).
3. dispatch: one worktree per Work project (.claude/worktrees/work-<branch>, or wherever under
   .claude/worktrees the branch already is), git-locked; refuse when dirty; queue while the last session
   waits for the owner or is paused; prompt says stay on the branch, never push.
4. cleanup, push, pr, guard: never remove or push the shared branch/worktree.
5. `unigent release <project>`: fast-forward Base to the shared branch, no push.
6. dev-mode on/status follow it.
7. e2e negative tests, README, docs/spec.md, orchestrator rules.
