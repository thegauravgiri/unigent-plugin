# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Task branches get standard names (`feature/<slug>`, `fix/<slug>`, `chore/<slug>`, `docs/<slug>`) instead of Claude Code's default `worktree-<name>`, without weakening cleanup's guarantee that it only removes unigent's own, merged work.
Done when:
- Naming: the session prompt in scripts/dispatch.sh (around line 179, the EnterWorktree instruction) tells the session to rename its worktree branch right after entering the worktree and before the first commit: `git branch -m <type>/<slug>`. The type comes from the brief (fix for bugs, docs for docs-only, chore for maintenance or bootstrap, otherwise feature). The slug is short kebab-case from the goal. If that name already exists locally or on origin, it adds a short suffix (e.g. `-2`). It never uses main, master, dev, develop or release names.
- Record: the session writes the final branch name to the task folder (e.g. `branch.txt` next to `worktree.txt`, or whatever the existing task-record convention suggests), and the result's `Branch:` line shows it.
- Cleanup: scripts/cleanup.sh identifies unigent's branches from the recorded branch names (task folders), not from the `worktree-` prefix. It still removes only branches and worktrees that unigent recorded AND that are merged, or as the current rules say. It never touches a branch it has no record of, even one that starts with feature/. It keeps recognising old `worktree-*` branches from tasks created before this change.
- Push: scripts/push (or whichever script backs `unigent push`) picks the task's recorded branch by default and still refuses shared branches. Check that the guard hook that blocks force pushes and pushes to shared branches still works with the new names.
- Docs: README / docs/spec.md and CHANGELOG mention the new naming. Bump the patch version as the repo's release convention says, but don't publish or tag a release.
- Tests: tests/e2e.sh (and any others) pass. Add cases for: (a) a dispatched session branch named `feature/<slug>` is recorded and shown; (b) cleanup removes a merged recorded `feature/...` branch; (c) negative test: cleanup leaves alone an unrecorded, merged `feature/manual-work` branch, an unrecorded unmerged one, and a recorded but unmerged one. Report the test output.
Context: Today every pushed task branch looked like `worktree-remove-start-from`, because dispatch tells sessions to use EnterWorktree, which names branches `worktree-<name>`, and cleanup relies on that prefix. The owner wants standard branch names on client remotes.
Read first: the repo's CLAUDE.md, docs/spec.md, scripts/dispatch.sh, scripts/cleanup.sh, the push script, hooks/, tests/e2e.sh.
Tools: bash, git, the repo's test scripts.
Out of bounds: no changes to the installed plugin cache (~/.claude/plugins/cache) or the owner's home (~/uhome); no release, tag or push; nothing else about dispatch, levels or caps.
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
