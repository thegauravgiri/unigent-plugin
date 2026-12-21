# Task result
Status: done
Summary: Setup and test commands now run with the normal PATH plus the login-shell PATH (cached per home) and existing user-local bin dirs, and a still-missing command is named with a fix in the log, dispatch line and prompt. Opt-out `off` in `<home>/setup-path` keeps the old PATH.
Evidence: `env -i HOME=<tmp> bash tests/e2e.sh`: 401 passed, 0 failed (395 before, 6 new checks incl. negative); bash -n and py_compile pass.
Files changed: scripts/projcfg.py, tests/e2e.sh, README.md, docs/spec.md, CHANGELOG.md, .agent/tasks/20261221-1025-make-worktree-setup-find/*
Branch: feature/setup-finds-user-local-tools
Open questions: none
Next step: Review and merge; no push done.
Lesson candidate: Extend PATH append-only (base entries first) so a feature that widens tool lookup cannot change which binary is found today.
