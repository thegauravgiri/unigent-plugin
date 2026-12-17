# Task result
Status: done
Summary: Per-project worktree setup (detected, confirmed, run in each new worktree with a time limit, failures reported to the session) and per-commit test baselines (record, diff, five runners plus a plain fallback) are in, opt-in, with no change for projects without config.
Evidence: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` -> 302 passed, 0 failed (about 40 new checks incl. detection per ecosystem, setup run/failure/timeout, secrets refused, pinned repo config, baseline record/diff, upgrade with no config, old-home gitignore). Syntax checks (bash -n, py_compile) pass. Negative: with no baseline for the commit nothing is called new; a new failing id is reported new only against a recorded baseline.
Files changed: scripts/projcfg.py (new), scripts/dispatch.sh, scripts/onboard.sh, scripts/sync_home.py, bin/unigent, templates/home/gitignore, templates/orchestrator.md, tests/e2e.sh, README.md, docs/spec.md, CHANGELOG.md, .agent/tasks/20261217-1521-phase-2-per-project-work/*
Branch: feature/worktree-setup-and-test-baseline
Open questions: none blocking. Plan critique: 5 blocking, all accepted (see critique.md).
Next step: owner review; push is due when you want it (`unigent push unigent-plugin feature/worktree-setup-and-test-baseline`), not done here.
Lesson candidate: e2e `check` evals run in the suite's own shell, so a `cd` into a worktree that is later removed breaks every following check; wrap in a subshell.
