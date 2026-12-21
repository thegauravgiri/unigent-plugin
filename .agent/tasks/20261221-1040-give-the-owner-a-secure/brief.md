# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Give the owner a secure way to approve a waiting session's high-risk step from their own terminal, so task sessions can accept it without trusting a relayed message from the orchestrator.
Done when:
- `unigent approve <project|task> ["note"]` run by the owner in a terminal writes a signed/local approval record (e.g. HMAC with a per-home secret the orchestrator never prints, or an approval file only writable by the owner's interactive command) that the task session can verify; the session's rules accept approval from that record and still refuse relayed text as approval.
- The orchestrator template tells the orchestrator never to run unigent approve itself (it must be the owner's command, e.g. via the ! prefix), and to tell the owner the exact command when a session refuses relayed approval.
- Threat note in docs/spec.md: what this protects against (prompt injection through relayed messages) and what it does not.
- Negative test in tests/e2e.sh proving the old behaviour is unchanged when the feature is not used (defaults keep today's behaviour), plus check lines for the new behaviour. Test count before/after reported; bash -n and py_compile pass.
- README, docs/spec.md, templates/orchestrator.md (if the orchestrator's rules change) and CHANGELOG updated with neutral examples.
Context: findings from a week of real use (61 tasks, 15-21 Dec 2026). Fix 5 of 5 from the owner-approved list: (1) quick checks for small changes, (2) auto-resume after network errors, (3) faster reuse and L3 slots, (4) setup finds user-local tools, (5) secure approval channel. Start: `git merge --ff-only feature/setup-finds-user-local-tools` in the task worktree if that branch exists (fixes are stacked; skip if it does not exist or is already in main).
Principles for every unigent change (the plugin serves any user, not one owner):
- Detect, don't assume: read what the repository says (remote host, default branch, lockfiles, test command). Ask once at onboarding only when unclear, and store the answer per project in the registry.
- Host-neutral: GitHub (`gh`), Azure DevOps (`az repos`) and GitLab (`glab`) through small adapters chosen from the remote URL; with no CLI, fall back to push only and print the web link.
- Defaults keep today's behaviour. Changes in how someone works are opt-in or asked once. Existing registries and homes upgrade with defaults that keep them working (an upgrade test proves it).
- Personal or client steps go through documented extension points in the owner's home, never into plugin code. No client names, hosts or org names in code, docs or tests.
- No secrets by default: nothing copies a real `.env` or credentials unless the owner opts in explicitly.
- Respect each user's own settings: commit attribution, branch naming and PR wording follow the user's Claude Code and project settings; the plugin adds no attribution of its own and strips none.
- Tests run only in a throwaway HOME: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`. Add `check` lines for each feature. Syntax checks: `bash -n scripts/*.sh scripts/hooks/*.sh bin/unigent tests/e2e.sh` and `python3 -m py_compile scripts/*.py scripts/hooks/*.py`.
- Update README, docs/spec.md, the orchestrator instructions (templates) and CHANGELOG for every user-visible change, with neutral examples.
- Branch: this task stacks on the previous plugin tasks. Before any edit, in your task worktree run `git merge --ff-only feature/setup-finds-user-local-tools` (a local branch descending from local main and the earlier plugin task branches) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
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
