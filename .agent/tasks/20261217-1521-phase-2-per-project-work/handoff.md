# Handoff
Goal: Per-project worktree setup commands and known-test-failure baselines.
Done: scripts/projcfg.py (detect, show, write, run-setup, baseline record/diff/status, extractors); `unigent onboard --setup`; dispatch runs setup in the new worktree (240 s total) and adds setup/baseline text to the prompt only when configured; `unigent project` and `unigent baseline` entries; baselines/ in the home gitignore (template and sync_home); README, spec, orchestrator rules, CHANGELOG (Unreleased); e2e checks.
Next: owner review; optional real-CLI smoke of a setup run on a real project; version bump belongs to a release.
Files touched: see result.md
How to verify: env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh (302 passed). Negative: checks "negative: without a baseline for the commit nothing is called new" and "a new failing test is reported as new (with the feature)".
Decisions: config is key:value lines; home storage default at projects/<p>/project.conf; repo file `.unigent/project.conf` is honoured only when the home file says `store: project` and its sha256 matches (read from the main checkout); copy-secrets only from home; setup total cap 240 s so dispatch fits a tool call; baseline cache keyed by full commit, first writer wins, newest 20 kept, refuses to record after failed setup or a dirty tracked tree; no registry column added so upgrades are trivial; sessions that make their own worktree are told to run the setup commands themselves.
Open questions: none.
