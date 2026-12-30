# unigent-plugin

Claude Code plugin (v0.2.3, see `.claude-plugin/plugin.json`) that turns one orchestrator session into a router for background Claude Code sessions, one per project. It keeps a registry and ledger, enforces escalation levels (L0-L3), usage caps and time budgets, surfaces task questions to the owner, and pushes only on request. This repo is the public code only; the owner's data lives in a private home folder (`$UNIGENT_HOME` or `~/.config/unigent/home`).

Read `README.md` for the product view and `docs/spec.md` for design rationale. `CHANGELOG.md` records releases.

## Stack and layout

Bash plus Python 3.8+ (stdlib only, no package manifest, no lockfile, no dependencies). Targets macOS, Linux, WSL and Git Bash on Windows, including bash 3.2.

- `bin/unigent`: single entry point; dispatches `unigent <cmd>` to `scripts/<cmd>.sh` or a `.py` helper.
- `scripts/*.sh`: commands (`dispatch`, `status`, `onboard`, `cleanup`, `push`, `reply`, `setup`, `start`, `usage`, `watchdog`, `sync-groups`, `dev-mode`). `lib.sh` is the shared helper file (sourced, never run); every `claude` CLI call lives in these scripts.
- `scripts/*.py`: `reg.py` (registry table), `discover.py`, `questions.py`, `usage.py`, `notify.py`, `trial_report.py`, `sync_home.py`, `paths.py`; `py.sh` finds a Python interpreter.
- `scripts/hooks/`: hook wrappers (`*.sh`) plus `hook.py` and `guard.py`; wired up in `hooks/hooks.json`.
- `commands/*.md`: the `/unigent:*` slash commands. `agents/*.md`: role subagents (builder, designer, researcher, verifier).
- `templates/`: orchestrator rules (`orchestrator.md`), task brief/result/handoff templates, and `home/` seed files copied into a new home.
- `tests/e2e.sh`: runs the end-to-end suite (parts in `tests/e2e/`, in parallel) with a stub `claude`; `tests/home-guard.sh` makes it refuse to run in a real home.
- `.claude-plugin/`: `plugin.json` (version) and `marketplace.json`.

## Install and run

No build step. Install as a plugin (`/plugin marketplace add`, `/plugin install unigent@unigent`, then `/unigent:setup`); see README "Install".

To run this checkout instead of the published copy: `bin/unigent dev-mode on` (and `off` / `status`). Do this only on request; it changes the machine's Claude Code plugin setup.

Read-only commands that work without a home folder: `bin/unigent help`, `bin/unigent version`, `bin/unigent path`. Most other commands exit with "no home folder set up" until `/unigent:setup` has run.

## Test and lint

- Tests: `tests/e2e.sh` (635 checks; `bash tests/e2e.sh <part>` runs one part). It writes to `$HOME` (git config, `~/.claude.json`, test homes), so never run it with your real HOME:
  `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`
  (add `/opt/homebrew/bin` to PATH if git, python3 or node live there; it needs `node` for the type check).
- Type check: `bin/unigent typecheck` (run it once with your real HOME before e2e; it writes the Claude Code plugin types). Panel tests: `claude plugin test .`.
- Syntax checks (no linter is configured): `bash -n scripts/*.sh scripts/hooks/*.sh bin/unigent tests/e2e.sh tests/e2e/*.sh` and `python3 -m py_compile scripts/*.py scripts/hooks/*.py`. Both pass. py_compile leaves `__pycache__/` (gitignored); delete it afterwards if you want a clean tree.
- When adding a feature, add a `check "<name>" '<command>'` line to a part in `tests/e2e/`.

## Conventions

- Bash scripts: `#!/usr/bin/env bash`, source `scripts/lib.sh`, use its helpers (`die`, `reg`, `ledger`, `native_path`, `pyx`) instead of reimplementing them. Stay portable: no bash 4 features, no GNU-only flags, no symlinks (the plugin copies files so Windows works).
- Python: run with `-I` (isolated mode) via `pyx`/`$UNIGENT_PY`; stdlib only; registry writes go through `reg.py` (locked, atomic, LF line endings only).
- Hooks must never break a session: every hook path exits 0 (the git guard's deny is the intentional exception, expressed through its JSON decision).
- Comments explain why, in plain sentences; scripts start with a short header comment describing usage.
- Registry and ledger are Markdown tables; the ledger holds counts and times only, never content.
- Secrets are masked before anything is written to logs, registry or lessons inbox. Keep that true for new write paths.
- Commits: short imperative subject, optionally with the feature in parentheses (e.g. "Make the daily task cap an owner setting (daily-cap)"). Releases are their own commit, "Release x.y.z". No AI attribution: no `Co-Authored-By` trailer, no "generated with" footer.
- Release steps: update `CHANGELOG.md` (newest section first), raise `version` in `.claude-plugin/plugin.json`, commit.

## Do not touch

- Never push, force-push, deploy or delete branches unless the owner asks in so many words. The plugin's own guard (`scripts/hooks/guard.py`) denies force pushes and pushes to `main`, `master`, `dev`, `develop`, `staging`, `production` and `release*`; do not weaken it.
- Do not edit the owner's home folder (registry, ledger, briefs, knowledge, groups, history) by hand or from tests; tests must use a throwaway HOME.
- Do not run `unigent dev-mode on`, `setup`, `usage --install` or `onboard` against a real machine as a test; they change `~/.claude` settings or the registry.
- Do not change `version` in `plugin.json` or `CHANGELOG.md` outside a release.
- Do not commit credentials, tokens, `.env` files or real project/client names and paths; use placeholders such as YOUR_API_KEY.
- `__pycache__/`, `.DS_Store` and `home/` are gitignored; keep them out of commits.
