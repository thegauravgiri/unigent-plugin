# Plan
1. dispatch.sh: prompt tells the session to `git branch -m <type>/<slug>` after EnterWorktree, write the name to branch.txt in its task folder, show it on the result's Branch: line.
2. hook.py: sync branch.txt into the task home (TASK_FILES); record the worktree's branch there if the session did not.
3. cleanup.sh: recognise unigent branches by branch.txt in <common dir>/unigent/tasks/*/ (plus legacy worktree-*); same merged/onboarding rules.
4. push.sh already reads Branch: from result.md; also fall back to branch.txt. Check guard with feature/ names.
5. Docs: README, spec, orchestrator.md, CHANGELOG, bump 0.2.4 (no tag).
6. Tests in tests/e2e.sh (a)(b)(c); run with throwaway HOME.
