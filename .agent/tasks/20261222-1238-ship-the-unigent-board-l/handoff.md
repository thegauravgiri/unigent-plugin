# Handoff
Goal: ship the unigent board inside the plugin, matching the panel in use.
Done: 0.3.0 (commit 24f4875): panel/ port, home and binary resolution, "not set up" message, README, tests. 0.3.1 (this follow-up): attachAgent, open ⤢ / watch ▸, primary "Open in main chat (o)", quick message, "you sent" line, failed-only echo, "b = board"; 2 new tests; README and CHANGELOG.
Next: install 0.3.1, check the panel loads and that open ⤢ hands over the terminal and returns; then remove the dev-mods copy of unigent-board (both register /unigent, /agent and the same pane id).
Files touched: see result.md.
How to verify:
- `claude plugin validate .` and `claude plugin test .` (negative test: "claude attach refused: nothing thrown..." in panel/tests/home.test.tsx)
- `tsc -p panel` (needs `.claude-plugin/types/`, written when Claude Code loads the mod; I copied the dev-mod's in, then removed them)
- `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`
Decisions:
- One change beyond the source: a failing clipboard copy after a failed attach is swallowed, so nothing is thrown.
- The source's footer "open in chat" and waiting line wording are taken too.
- Kept from 0.3.0: `panel/` is run with `claude plugin test .` from the root; board auto-opens only in the orchestrator session.
Limits:
- Real `claude attach` handover not exercised. Windows cannot hand over the terminal, so the command is copied there.
- Not tested as a marketplace install; installed plugins' hooks modules depend on a rollout flag (`tengu_plugin_hooks_modules`).
Open questions: none
