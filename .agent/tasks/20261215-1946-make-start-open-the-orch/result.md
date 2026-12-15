# Task result
Status: done
Summary: start.sh now checks `claude agents --json --all` and runs `claude attach <id>` when a background session has the home as its cwd (most recent wins). Task sessions, --new, no-background and failing/invalid JSON behave as before.
Evidence: e2e 139 passed, 0 failed; with the old start.sh the two new attach checks FAIL (137 passed, 2 failed).
Files changed: scripts/start.sh, tests/e2e.sh, .agent/tasks/20261215-1946-make-start-open-the-orch/*
Branch: fix/start-attach-background
Open questions: none
Next step: review and merge fix/start-attach-background (no push done)
Lesson candidate: `git`-fresh worktrees branch from origin/main, which can lag local main; reset to local main first.
