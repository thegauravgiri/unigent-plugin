# Task result
Status: done
Summary: A project can now opt into one shared working branch that dev mode runs, with `unigent release` to go live and `dev-mode off` to go back; the two unmerged task branches are merged into `dev`. Nothing was pushed and your registry and ~/.claude were not touched; the switch-over commands are in handoff.md.
Evidence: tests/e2e.sh 466 passed, 0 failed; `claude plugin test .` 84 pass, 0 fail
Evidence: origin/main fetched and merged (already up to date); locking and dev-mode switching tested with a stub `claude` only
Files changed: scripts/ (lib, dispatch, cleanup, dev-mode, release (new), reg.py, push, pr, reply, autoresume, hooks/guard.py), bin/unigent, templates/orchestrator.md, tests/e2e.sh, README.md, docs/spec.md, plus the two merged branches
Branch: dev
Open questions: none
Next step: When no task is working, run the commands in handoff.md (`reg set unigent-plugin Work dev`, `dev-mode on`, restart).
Lesson candidate: Keep a new per-project setting out of the registry table when an older published copy may rewrite it (`dev-mode off` would drop an unknown column).
