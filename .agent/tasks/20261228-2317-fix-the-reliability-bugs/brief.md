# Task brief
Project: unigent-plugin
Goal: Fix the reliability bugs and slow paths below, found by an audit on 28 Dec 2026. Line numbers are from that day and may have moved.
How to work: this shared worktree is the live plugin (dev mode): every running session executes its hooks and scripts. Edit and test in a scratch clone outside the repository, with a temporary HOME and UNIGENT_HOME, then bring finished, tested commits into the shared worktree in one step. Never leave a half-edited script there, and never run tests against the real home.
Bugs (reproduce each first, rerun after the fix):
1. livechg.py:145 marks a task with no commits as merged (an untouched tip is always an ancestor of base), and merged.txt is permanent, so a later real merge is missed. Record the start commit at dispatch and skip while the tip equals it. Existing wrong records (branches whose reflog shows only their creation) must correct themselves.
2. watchdog.sh:22,89 exits after one failed `claude agents` listing, leaving a session without a budget. Exit on "unknown" only after 3 successful listings without the session.
3. dispatch.sh:223 (cap check) to :656 (launch) has no lock: two simultaneous dispatches both pass max-working and project-slots. Reserve the slot under a lock until the registry write; a crashed dispatch must not hold it forever.
4. cleanup.sh:103 never removes `blocked` sessions that have no process, and :179 then skips the project's leftover worktrees. Treat blocked without a pid as finished, but never one whose question the owner has not answered, and keep the registry and unmerged-work checks.
5. cleanup.sh:57 and livechg.py:145 miss rebased merges: also accept `git cherry` with no `+` lines. Leave multi-commit squash merges unrecognised rather than guess.
6. watchdog.sh:70 can log a stop against the project's latest task instead of its own, and may stop a session on the wrong budget. Pass the task ID as an argument.
7. status.sh:111 trusts a stale pid file, so a reused pid blocks housekeeping. Remove it on exit and check the command as well.
8. A setup command that fails the same way on repeated dispatches (one project: 27 of 30, a missing tool) is only logged. Say it once, clearly, in the dispatch output, with the missing command's name.
Speed:
- status waits 5 s on nearly every call for housekeeping that takes up to 52 s. Print the last finished housekeeping result with its time and do not wait.
- cleanup: list agents once per run, use one `git for-each-ref --merged` per repository (now about 1,400 git calls, 35 s for 15 projects).
- py.sh:5 starts Python twice per hook call; cache the interpreter path safely (guard: 62 ms to about 40 ms).
- tests/e2e.sh: split it into independent parts, each with its own HOME, UNIGENT_HOME and temp folder instead of fixed /tmp names, that run at the same time, with the number of parallel parts limited. All checks still run and one command still runs them all.
Done when:
- Each bug has a check in tests/e2e.sh that fails on the old code and passes on the new; negative test: unmerged work and sessions waiting for the owner are never removed.
- The whole e2e suite passes; report its time and the status and cleanup times before and after.
- docs/spec.md and CHANGELOG.md updated; no release.
Read first: CLAUDE.md, docs/spec.md
Helper: diff, because the bugs can be reproduced and cleanup removes things
Fixes: none
Trial: none
Proof: none
Live change: no
Time check: tests/e2e.sh (over 7 minutes today)
Out of bounds: the owner's home folder and its data; do not weaken guard.py; no push, no release; no AI attribution
Needs owner approval for: push, deploy, delete, release
Final message: use the task result format
