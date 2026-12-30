# Handoff
Goal: "o: chat" switches to the agent directly also when the orchestrator is a background session.
Done:
- `attachAgent`: in background mode calls `openHere` at once (no confirm banner).
- `openHere`: in background mode a rejection, or an exit other than 0/130, shows the switch banner with the reason (at most 80 characters). Normal terminal behaviour unchanged.
- Tests and README updated.
Next: owner checks it in the real agent view.
Files touched: panel/register.tsx, panel/tests/home.test.tsx, README.md
How to verify: `claude plugin test .`; `bin/unigent typecheck`; `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (takes about 10 minutes). Negative: "a switch refused / refused while busy / ending in an error falls back to the notice".
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- Cause: not a Claude Code update as the brief guessed. `claude agents --json` reports the orchestrator as `kind: background` because it is one, and the early return was added in our release 0.3.2 (a38de5d); 0.3.1 attached directly.
- The plugin types of 2.1.358 have no session-switch call, and `claude --help` / `claude agents --help` show none, so `claude attach` is the only direct way. The web changelog was not consulted; the installed CLI and types were.
- No confirm banner in background mode: the owner asked for an immediate switch.
- While busy (a question open, a turn holding the terminal) background mode shows the banner with that reason instead of the copy-command toast.
- README changed; CHANGELOG left for the release.
Limits:
- Not tried in the real agent view. `claude attach` run from inside a background session may open the agent inside the orchestrator's window rather than move the outer view; then picking "unigent" in that inner list would not be the way back, Esc would (the terminal-mode hint is "← then Esc").
- If attach exits 0 without switching, no notice appears.
Open questions:
- none
