# Handoff
Goal: start.sh attaches only to a still-running background orchestrator session.
Done: dropped --all in start.sh; stub returns agents-all.json for --all calls; added checks for an exited session (continues) and a running state-done session with pid (attaches).
Next: owner review and merge.
Files touched: scripts/start.sh, tests/e2e.sh
How to verify: env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh (takes about 2 min); negative test is "start ignores exited session (only in --all)".
Decisions: no pid/state filter, because the listing without --all already contains only live sessions.
Open questions: none
