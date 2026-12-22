# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Let the owner close task sessions by hand from the live panel. Also label each agent row by its task instead of a bare "lead", so two leads in one project can be told apart.
Done when:
- Labels: in an expanded project, each task session row shows a short task label (from the task slug or result summary, e.g. "width + tree", "release 0.3.4") and its state; finished sessions are dimmed, so the working one stands out. Helpers stay as tree children under their own task's row.
- Close one: an agent row's detail view has a "Close session" action (a button and a key; pick one that does not clash with p/l/u/q, j/k or r/n). It asks for confirmation inline ("Close <label>? y / n") before it acts.
- Close all finished: a project row's detail view has "Close finished sessions" with the same confirmation. It closes only sessions whose result is done or failed and that are idle.
- Safety, enforced in code and tested:
  - Never close a session that is working, waiting for input or paused. Show the action as unavailable and say why.
  - Closing stops the session only. Its conversation is kept, as with unigent pause and dispatch reuse. Never delete a worktree or branch that holds unmerged or uncommitted work; leave those to unigent cleanup's existing rules.
  - Reuse unigent's own code path for stopping a session (look at how unigent pause, cleanup and dispatch reuse stop one). If no single command fits, add a small subcommand to bin/unigent, e.g. "unigent close <project> [session|--finished]", with the same rules, plus tests in tests/e2e.sh, rather than stopping processes from the panel directly. Record a ledger row for each close, as the other commands do.
  - After a close, the panel refreshes, and the closed row is gone.
- Negative tests: a close on a working session is refused; a close on a finished session whose worktree has uncommitted changes stops the session but leaves the worktree; "Close finished" in a project with one working and two done sessions closes only the two.
- claude plugin test . and the e2e suite pass. result.md has a 70-column frame of an expanded project with the new labels and of the confirm prompt.
- On a new branch from origin/main (main includes 0.3.4). Leave the version at 0.3.4. No push.
Context: Today each finished task session stays open up to 24h until unigent status or unigent cleanup closes it. The owner wants a manual button too. Read the handoffs of tasks 20261222-2030-find-out-whether-claude (agent tree) and 20261222-2112-release-the-plugin-as-0.
Read first: the project's CLAUDE.md, docs/spec.md (session lifecycle, cleanup, pause), the two handoffs
Tools: claude plugin test ., bash tests/e2e.sh (in a throwaway home), git
Helper: none, because this is one feature in the panel plus maybe one small command
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the e2e suite; time one run first
Out of bounds: anything under ~/.claude; main directly; changing cleanup's existing rules; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
