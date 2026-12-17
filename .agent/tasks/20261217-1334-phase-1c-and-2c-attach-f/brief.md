# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Phase 1c and 2c. Attach files to tasks, reuse finished idle sessions instead of queuing, and add general orchestrator rules.
Done when:
- `unigent dispatch ... --attach <file>` (repeatable) copies files (screenshots, logs, PDFs) into the task folder's context/ at dispatch, and the brief given to the session lists them. Missing file: refuse with a clear message. Works on macOS and Linux temp paths. Size limit with a clear error. Orchestrator rule: copy any file the user sends into the home's attachments folder at once (temp screenshot folders are cleaned quickly), then pass it with --attach.
- Session reuse: today a new task for a project whose session finished (Status done) but is still idle is queued as "project busy". New behaviour behind a per-user setting (default on, documented): if the session's task is done and it has been idle at least N minutes (default 5), dispatch stops it (transcript kept) and starts the new task. Never stop a session that is working, waiting for input, or paused. A brief with `Fixes: <task id>` of that session's task resumes it in place instead (existing resume path). Ledger records the reuse.
- Orchestrator instructions (general wording): say what you are waiting for and roughly how long when a step takes minutes; when a UI request is ambiguous, name the exact element back before dispatching; branch and PR targets come from the registry.
- Tests: attach (copy, listing, missing file, size limit); reuse (done+idle reused, needs-input not, working not, paused not, setting off keeps queuing, Fixes resumes). Negative test: the done+idle case queues on the old code.
Read first: CLAUDE.md; scripts/dispatch.sh, status.sh, pause.sh, lib.sh; templates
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
- Branch: this task stacks on the previous plugin tasks. Before any edit, in your task worktree run `git merge --ff-only feature/unigent-pr-command` (a local branch descending from local main and feature/project-base-branch) and confirm HEAD contains it. Do not push. Do not touch the real unigent home or ~/.claude settings.
