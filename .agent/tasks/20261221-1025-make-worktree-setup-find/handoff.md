# Handoff
Goal: Worktree setup/test commands find tools installed outside the default PATH.
Done: `projcfg.build_path` (base PATH, login-shell PATH cached at `<home>/cache/login-path` for 24 h keyed on $SHELL, existing user-local dirs), used by `popen`; missing-tool detection with hints; opt-out; 6 e2e checks; README, spec, CHANGELOG. Stacked on feature/reuse-finished-sessions-l3-slots (fast-forwarded); origin/main merged (already up to date).
Next: owner review; orchestrator.md unchanged (no rule change).
Files touched: scripts/projcfg.py, tests/e2e.sh, README.md, docs/spec.md, CHANGELOG.md, task files.
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (401 pass). Negative: with `off` in `<home>/setup-path` the fake tool in ~/.local/bin is not found and setup fails as before.
Decisions: On by default but append-only, so a tool found today is found in the same place; opt-out provided. Login shell runs non-interactive (`-l -c`), never project files. Dedup of extra dirs requires the dir to exist. Hint for pnpm/yarn is `corepack enable`; others get a PATH-in-setup-command suggestion. Applies also to the baseline test command (shared popen).
Open questions: none
