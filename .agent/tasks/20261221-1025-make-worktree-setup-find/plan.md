# Plan
- projcfg.py: build_path() = base PATH first (unchanged), then login-shell PATH (cached in <home>/cache/login-path, keyed on $SHELL, 24 h), then existing common user-local dirs (~/.local/bin, ~/.cargo/bin, ~/.volta/bin, ~/.pyenv/shims, ~/.local/share/pnpm, ~/Library/pnpm, nvm current, ~/.bun/bin, ~/go/bin). Append-only, dedup. Applied in popen (setup + test command). Never sources project files.
- Opt-out: home file `setup-path` = off (or UNIGENT_USER_PATH=off) keeps today's PATH.
- Missing tool: parse "X: command not found"/exit 127, add log line + hint (corepack enable for pnpm/yarn, add path to setup command otherwise); shown in dispatch line and prompt.
- Tests in tests/e2e.sh; README, spec, orchestrator (no rule change), CHANGELOG.
