# Task result
Status: done
Summary: start.sh no longer passes `--all`, so exited background sessions are never attached to; a newer terminal conversation opens with `claude --continue`. Running sessions are still attached to, including state `done` with status busy/idle and a pid.
Evidence: read-only check of the real CLI: `claude agents --help` says --all "also include[s] completed background sessions". Without --all: 4 rows, every one with a pid (background done/busy, done/idle, working/busy, plus one interactive). With --all: 28 rows, 24 more, all finished (state done or stopped, no pid, no status). So dropping --all is enough; no extra filter needed, and state `done` is not filtered. e2e: 141 passed, 0 failed; with the 661c788 start.sh the new "exited session" check fails (140 passed, 1 failed).
Files changed: scripts/start.sh, tests/e2e.sh, task files
Branch: fix/start-attach-background
Open questions: none
Next step: review and merge fix/start-attach-background (no push done)
