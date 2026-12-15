# Handoff
Goal: make `./start` attach to the orchestrator when its conversation is a background session.
Done: start.sh attach logic; 8 e2e checks for it.
Next: owner review and merge.
Files touched: scripts/start.sh, tests/e2e.sh
How to verify: env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh (invalid/empty JSON checks are the negative tests).
Decisions: used `--all` like watchdog so a `done` background session is listed; matched by resolved cwd == home (not name), since task sessions never run in the home; sort by startedAt.
Open questions: none
