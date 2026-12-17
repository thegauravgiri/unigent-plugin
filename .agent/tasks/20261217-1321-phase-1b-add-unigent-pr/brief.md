# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Phase 1b. Add `unigent pr <project> [branch] [--dry-run]`: push the task branch and open a pull request into the project's `Base`, on any git host.
Done when:
- Depends on the Base column from the earlier plugin task (branch merged into local main; read its handoff.md if present).
- Host from the remote URL: github.com/GitHub Enterprise -> `gh pr create`; dev.azure.com / *.visualstudio.com -> `az repos pr create`; gitlab -> `glab mr create`. Missing CLI or unknown host: push only and print the web URL to open one. Never force-push; same shared-branch refusals as `unigent push`.
- Title and description from the task's result.md (summary, evidence, live-change steps); the user can pass `--title`/`--body-file`. The plugin adds no attribution line and strips none.
- After creating it, report the PR id/URL and whether it merges cleanly (host's merge status), or the conflicting files when it does not. `--dry-run` shows branch, remote, target, title and commits without doing anything.
- An existing open PR for the branch is reported, not duplicated.
- Task-session instructions: before writing the result, merge `origin/<base>` into the task branch (no rebase of shared history), resolve conflicts, rerun the checks, and say so in the result.
- Orchestrator instructions: use `unigent pr` when the owner asks for a pull request; take the target from the registry, never from memory.
- Tests with stub `gh`/`az`/`glab` on PATH: each host, missing CLI, unknown host, existing PR, conflict report, dry-run, refusal of shared branches. Negative test: a PR into a non-default Base targets Base (fails without the feature).
Read first: CLAUDE.md; scripts/push.sh, lib.sh, reg.py; templates (orchestrator and task-session rules); docs/spec.md
Tools: git, bash, python3, the e2e suite
Helper: none
Fixes: none
Trial: none
Live change: no
Time check: the full e2e suite
Out of bounds: the real unigent home; ~/.claude settings; pushing; real git hosts (stubs only)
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
- Branch: this task stacks on the previous plugin task. Before any edit, in your task worktree run `git merge --ff-only feature/project-base-branch` (it is a local branch that descends from local main) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
