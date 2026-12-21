# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Resume a task session automatically when its turn ended on a transient API/network error (ENOTFOUND, 'response stopped arriving', connection reset, 5xx/overloaded), instead of waiting for a human to notice.
Done when:
- Detection from the Stop hook / status sync of the session's last turn ending on such an error (not on a normal result or a needs-input question).
- Retry with backoff (e.g. 1, 3, 10 minutes; max 3 attempts per task), sending a clearly labelled orchestrator note ('your last turn failed on a network error; continue where you were'); each retry recorded in the ledger; after the last attempt the project shows a clear status and the owner gets one notification. Configurable/off via a home file (e.g. auto-resume: off), default on with the limits above.
- Never resumes a paused session, a session waiting for the owner, or after the budget is spent.
- Negative test in tests/e2e.sh proving the old behaviour is unchanged when the feature is not used (defaults keep today's behaviour), plus check lines for the new behaviour. Test count before/after reported; bash -n and py_compile pass.
- README, docs/spec.md, templates/orchestrator.md (if the orchestrator's rules change) and CHANGELOG updated with neutral examples.
Context: findings from a week of real use (61 tasks, 15-21 Dec 2026). Fix 2 of 5 from the owner-approved list: (1) quick checks for small changes, (2) auto-resume after network errors, (3) faster reuse and L3 slots, (4) setup finds user-local tools, (5) secure approval channel. Start: `git merge --ff-only feature/light-checks` in the task worktree if that branch exists (fixes are stacked; skip if it does not exist or is already in main).
Principles for every unigent change (the plugin serves any user, not one owner):
- Detect, don't assume: read what the repository says (remote host, default branch, lockfiles, test command). Ask once at onboarding only when unclear, and store the answer per project in the registry.
- Host-neutral: GitHub (`gh`), Azure DevOps (`az repos`) and GitLab (`glab`) through small adapters chosen from the remote URL; with no CLI, fall back to push only and print the web link.
- Defaults keep today's behaviour. Changes in how someone works are opt-in or asked once. Existing registries and homes upgrade with defaults that keep them working (an upgrade test proves it).
- Personal or client steps go through documented extension points in the owner's home, never into plugin code. No client names, hosts or org names in code, docs or tests.
- No secrets by default: nothing copies a real `.env` or credentials unless the owner opts in explicitly.
- Respect each user's own settings: commit attribution, branch naming and PR wording follow the user's Claude Code and project settings; the plugin adds no attribution of its own and strips none.
- Tests run only in a throwaway HOME: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`. Add `check` lines for each feature. Syntax checks: `bash -n scripts/*.sh scripts/hooks/*.sh bin/unigent tests/e2e.sh` and `python3 -m py_compile scripts/*.py scripts/hooks/*.py`.
- Update README, docs/spec.md, the orchestrator instructions (templates) and CHANGELOG for every user-visible change, with neutral examples.
- Branch: this task stacks on the previous plugin tasks. Before any edit, in your task worktree run `git merge --ff-only feature/light-checks` (a local branch descending from local main and the earlier plugin task branches) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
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
