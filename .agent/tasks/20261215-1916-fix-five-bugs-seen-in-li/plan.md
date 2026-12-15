# Plan (L1, five bugs, one commit each; each check written first and seen failing)
Note: this worktree itself was cut from origin/main (bug 1 in action); reset to local main before any edit.
1. Base branch: dispatch resolves the local default branch (lib.sh default_branch), warns when it is ahead of its
   upstream, sets worktree.baseRef=head in the session settings, and the prompt tells the session to run
   `git merge-base --is-ancestor <default> HEAD` after entering the worktree and stop if false.
2. questions.py: a Status: done message is never a question, whatever the agent state; needs input without a
   Question block shows the Summary as needs-input; Question block shows as before.
3. usage.py: validate snapshot (updated_at, percent 0-100, resets_at in (now, now+8d]); stale or invalid ->
   "usage: unknown (snapshot from <time>, stale|invalid)". Document `unigent usage --install` (README, header).
4. dispatch: L0 + (Live change: yes | ssh/deploy/migrate/production in the brief, ignoring template boilerplate)
   -> sonnet/medium unless --model/--effort given.
5. `unigent pause <project>` (scripts/pause.sh): claude stop, Status=paused + Paused=<time> (new registry column),
   status.sh/hook keep paused, cleanup keeps it, caps and one-per-project ignore paused sessions, resume works.
Then CHANGELOG (Unreleased), orchestrator.md (#2, #5), full suite.
