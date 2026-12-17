# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Phase 3. Track live changes after merge, an after-merge hook point, a lessons review, and a personal usage report.
Done when:
- Live changes: the brief and result templates ask "takes effect on the first deploy with no manual steps (caches, migrations, settings)?". `unigent status` lists merged tasks marked `Live change: yes` as "merged, not confirmed" until the owner confirms (`unigent confirm <task>` or similar). Where the host exposes build status (GitHub Actions via gh, Azure Pipelines via az, GitLab CI via glab), show the run for the merge commit; otherwise say it is unknown. How to check the app itself comes from the task's handoff.md, not the plugin.
- After-merge hook: a documented extension point in the owner's home (for example `hooks/after-merge` executable, or a group rule) that receives the task id, project, branch, PR id and result.md path when unigent sees a task's branch merged. Ships with no hook; docs give a neutral example (post a note, create a tracker item).
- Lessons: `unigent lessons` reads knowledge/inbox.md, removes duplicates, groups by project and group, and writes proposals: project-specific lessons as a draft change to that project's instructions, general ones as draft patterns. Nothing is applied without the owner; client-group isolation stays as specified. Marks reviewed items.
- Report: `unigent report [--since DATE]` from the ledger and inbox only: tasks per day and level, time to result, outcomes, queue reasons, follow-up rounds, pushes, unreviewed lessons, and plain suggestions when a pattern is clear (many "project busy" queues, many conflict rounds, a large inbox). No content, no transcripts.
- Short reports (general rule; the owner observed that long explanations waste tokens and reading time):
  - Orchestrator report template, 5 lines: `<project> · <task> · done | needs input | failed`, `Changed:`, `Checks:`, `Decide:` (only when needed), `Next:`. Details only on request or when something is risky.
  - result.md field limits in the result template and task-session instructions: Summary at most 2 sentences, Evidence at most 3 lines, Open questions only real decisions. Explanations, decisions and reasoning go to handoff.md, which the orchestrator reads only on request.
  - The trial/report tooling and any parser of result.md keep working with the shorter fields (test it).
- Tests: status listing of merged live changes and confirm; build-status stubs per host and none; hook called with the right arguments and absent hook is fine; lessons dedupe and grouping with fixtures; report numbers on a fixture ledger. Negative test: a merged live change is not listed on the old code.
Read first: CLAUDE.md; scripts/status.sh, cleanup.sh, lib.sh, trial_report.py; templates; docs/spec.md "Knowledge"
Tools: git, bash, python3, the e2e suite
Helper: none
Fixes: none
Trial: none
Live change: no
Time check: the full e2e suite
Out of bounds: the real unigent home; ~/.claude settings; pushing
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
- Branch: this task stacks on the previous plugin tasks. Before any edit, in your task worktree run `git merge --ff-only feature/worktree-setup-and-test-baseline` (a local branch descending from local main and the earlier plugin task branches) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
