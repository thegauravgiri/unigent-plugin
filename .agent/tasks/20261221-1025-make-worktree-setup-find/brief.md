# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make worktree setup find tools installed outside the default PATH (user-local pnpm, uv tool installs, pyenv/nvm/volta shims, ~/.local/bin), so setup stops failing with 'command not found'.
Done when:
- Before running the setup/test command, dispatch builds the PATH from the owner's login shell environment (e.g. capture it once with the user's shell in login mode, cached per home) plus common user-local bin dirs that exist; never sources arbitrary project files.
- When a command is still not found, the setup log and the dispatch line name the missing tool and suggest the exact fix (e.g. corepack enable or add the path to the project's setup command).
- Covered by a test using a fake tool in a temp user-local bin dir that is not on the base PATH.
- Negative test in tests/e2e.sh proving the old behaviour is unchanged when the feature is not used (defaults keep today's behaviour), plus check lines for the new behaviour. Test count before/after reported; bash -n and py_compile pass.
- README, docs/spec.md, templates/orchestrator.md (if the orchestrator's rules change) and CHANGELOG updated with neutral examples.
Context: findings from a week of real use (61 tasks, 15-21 Dec 2026). Fix 4 of 5 from the owner-approved list: (1) quick checks for small changes, (2) auto-resume after network errors, (3) faster reuse and L3 slots, (4) setup finds user-local tools, (5) secure approval channel. Start: `git merge --ff-only feature/reuse-finished-sessions-l3-slots` in the task worktree if that branch exists (fixes are stacked; skip if it does not exist or is already in main).
Principles for every unigent change (the plugin serves any user, not one owner):
- Detect, don't assume: read what the repository says (remote host, default branch, lockfiles, test command). Ask once at onboarding only when unclear, and store the answer per project in the registry.
- Host-neutral: GitHub (`gh`), Azure DevOps (`az repos`) and GitLab (`glab`) through small adapters chosen from the remote URL; with no CLI, fall back to push only and print the web link.
- Defaults keep today's behaviour. Changes in how someone works are opt-in or asked once. Existing registries and homes upgrade with defaults that keep them working (an upgrade test proves it).
- Personal or client steps go through documented extension points in the owner's home, never into plugin code. No client names, hosts or org names in code, docs or tests.
- No secrets by default: nothing copies a real `.env` or credentials unless the owner opts in explicitly.
- Respect each user's own settings: commit attribution, branch naming and PR wording follow the user's Claude Code and project settings; the plugin adds no attribution of its own and strips none.
- Tests run only in a throwaway HOME: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`. Add `check` lines for each feature. Syntax checks: `bash -n scripts/*.sh scripts/hooks/*.sh bin/unigent tests/e2e.sh` and `python3 -m py_compile scripts/*.py scripts/hooks/*.py`.
- Update README, docs/spec.md, the orchestrator instructions (templates) and CHANGELOG for every user-visible change, with neutral examples.
- Branch: this task stacks on the previous plugin tasks. Before any edit, in your task worktree run `git merge --ff-only feature/reuse-finished-sessions-l3-slots` (a local branch descending from local main and the earlier plugin task branches) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
Read first: CLAUDE.md, docs/spec.md, scripts/dispatch.sh, scripts/lib.sh, scripts/reply.sh, tests/e2e.sh.
Tools: bash, python3, the e2e suite in a throwaway HOME.
Helper: none, because it is a contained change with its own tests.
Fixes: none
Trial: none
Live change: no
Time check: the e2e suite; time one run first.
Out of bounds: no push; do not edit the owner's home (/Users/gauravgiri/uhome).
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format.
