# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Phase 2. Per-project worktree setup commands and known-test-failure baselines.
Done when:
- Problem (seen in six real projects): a fresh worktree lacks installed dependencies, generated files and local config, so each session rediscovers setup; and sessions re-check "the same N failures as the base branch" by hand.
- Setup: onboarding (and `unigent onboard --setup <project>`) proposes setup commands from what the repo shows (package-lock/pnpm/yarn -> install; composer.lock -> composer install; uv.lock/poetry/requirements -> env sync; note editable Python installs pointing at the main checkout). The owner confirms or edits. Stored where the owner chooses: the private unigent home (default) or the project's instructions (shared with teammates). Dispatch runs them in each new task worktree before the session starts, with a time limit, logging to the task folder; a failure is reported to the session, not fatal.
- Document Claude Code's `.worktreeinclude` (https://code.claude.com/docs/en/worktrees.md) as an option for placeholder test config. The plugin never copies a real `.env` or secrets unless the owner opts in per project, with a warning.
- Baseline: a per-project test command (detected and confirmed like setup). The first task on a given base commit records the failing test ids on that commit into a cache keyed by commit hash; later sessions run the suite and report only new failures (task-session instructions explain how). Runner-agnostic: store command and a failing-id extractor per known runner (pytest, vitest/jest, phpunit/pest, go test) with a plain fallback (exit code plus last lines).
- Tests with small fixture repos: setup detection per ecosystem, setup run and failure, secrets not copied by default, baseline record and new-failure diff, upgrade with no setup configured (today's behaviour). Negative test: a new failing test is reported as new only with the feature.
Read first: CLAUDE.md; scripts/onboard.sh, discover.py, dispatch.sh, lib.sh; templates; docs/spec.md
Tools: git, bash, python3, the e2e suite
Helper: plan (the storage location and baseline cache are shared formats other tasks build on)
Fixes: none
Trial: none
Live change: no
Time check: the full e2e suite
Out of bounds: the real unigent home; ~/.claude settings; pushing; real secrets
Needs owner approval for: push
Final message: use the task result format

Principles for every unigent change (the plugin serves any user, not one owner):
- Detect, don't assume: read what the repository says (remote host, default branch, lockfiles, test command). Ask once at onboarding only when unclear, and store the answer per project in the registry.
- Host-neutral: GitHub (`gh`), Azure DevOps (`az repos`) and GitLab (`glab`) through small adapters chosen from the remote URL; with no CLI, fall back to push only and print the web link.
- Defaults keep today's behaviour. Changes in how someone works are opt-in or asked once. Existing registries and homes upgrade with defaults that keep them working (an upgrade test proves it).
- Personal or client steps go through documented extension points in the owner's home, never into plugin code. No client names, hosts or org names in code, docs or tests.
- No secrets by default: nothing copies a real `.env` or credentials unless the owner opts in explicitly.
- Respect each user's own settings: commit attribution, branch naming and PR wording follow the user's Claude Code and project settings; the plugin adds no attribution of its own and strips none.
- Tests run only in a throwaway HOME: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`. Add `check` lines for each feature. Syntax checks: `bash -n scripts/*.sh scripts/hooks/*.sh bin/unigent tests/e2e.sh` and `python3 -m py_compile scripts/*.py scripts/hooks/*.py`.
- Update README, docs/spec.md, the orchestrator instructions (templates) and CHANGELOG for every user-visible change, with neutral examples.
- Branch: this task stacks on the previous plugin tasks. Before any edit, in your task worktree run `git merge --ff-only feature/attach-files-and-session-reuse` (a local branch descending from local main and the earlier plugin task branches) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
