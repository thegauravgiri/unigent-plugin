# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Phase 1a. Give every project a target ("base") branch used everywhere, and fix three housekeeping bugs.
Done when:
- Problem (seen in real use): teams that merge into `dev`/`develop` get task branches cut from the remote default branch, pull requests opened against it, and cleanup judging "merged" against the main checkout's current branch. Claude Code's `worktree.baseRef` only takes `fresh` or `head` (not a branch name; https://code.claude.com/docs/en/worktrees.md).
- Registry: a `Base` column. Default when unset = the remote's default branch (today's behaviour); existing registries upgrade without edits. `unigent reg set <p> Base <branch>` works.
- Onboarding detects it: remote default branch; if a `dev`/`develop`-style branch exists on the remote and recent merge commits target it, propose it and ask once; non-interactive onboarding keeps the default.
- Dispatch creates the task worktree itself from `origin/<base>` (fetch first; fall back to local `<base>` with a warning when there is no remote), then starts the background session in that worktree (`claude --bg --worktree <name>` reopens an existing worktree of that name, per the docs), keeping today's branch renaming into `<type>/<slug>` and `branch.txt`. Keep the current warning about local commits ahead of origin, now about `<base>`.
- Push and cleanup use `Base`: cleanup treats a task branch as merged when it is in `origin/<base>` (or local base without a remote). Never delete unmerged work; dry-run shows the reason per item.
- Bug: the e2e suite must never write into a real unigent home. Add a guard so tests fail fast if HOME is the user's real home or the configured unigent home is outside the throwaway HOME.
- Bug: a finished session left idle for hours keeps the project "working" or holds its slot; the watchdog marks it finished/idle within its normal interval after the result is written (look at the ledger pattern: tasks marked finished 416 and 419 minutes after dispatch).
- Tests: base default, base set to a non-default branch (worktree starts there, cleanup recognises a merge into it, push target), upgrade of an old registry, no-remote repo, the real-home guard. Negative test: the non-default-base worktree check fails on the old code.
Read first: CLAUDE.md; scripts/dispatch.sh, cleanup.sh, push.sh, onboard.sh, reg.py, lib.sh, watchdog.sh; docs/spec.md "Repository setup"
Tools: git, bash, python3, the e2e suite
Helper: diff (cleanup deletes worktrees and branches; a wrong merge test would delete unmerged work)
Fixes: none
Trial: none
Live change: no
Time check: the full e2e suite; time it once before relying on repeated runs
Out of bounds: the real unigent home; ~/.claude settings; pushing
Needs owner approval for: push, delete outside test sandboxes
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
- Work on a new branch from local `main` (it is ahead of origin/main; that is expected). Do not push. Do not touch the real unigent home or ~/.claude settings.
