# Handoff
Goal: ship the live board inside the plugin, matching the panel the owner approves.
Done: 0.3.0 to 0.3.3 (see git log), then the owner's three fixes, ported from the local copy as of 14:26: boxed message field; peek Button "chat" plus "(opens it here · come back with ← then Esc)"; no n-hotkey header button (▲ count is plain text); no Input labels (› is in the placeholder); name padding outside the row Buttons. These answer the earlier open question about the 14:22 tweaks.
Next: decide on the newer local-copy changes (below) before deleting that copy; look at the board in a real terminal.
Not included (added to the local copy while the e2e suite ran): `BANNER` two-row "unigent" header with the plugin version (`Board.version`), and `fold()` expandable lines in renderAgent. A port must read the version from `$.plugin.root`, not through the local copy's `unigent($)` path.
How to verify: `claude plugin validate .`; `claude plugin test .`; `tsc -p panel`; `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`
Decisions:
- The `n` hotkey is removed, as the owner's fix overrides the brief's "n focuses the first answer"; README and CHANGELOG updated.
- Version stays 0.3.3, which has not been pushed or released.
Not tested: real terminal drawing (the engine's `key:` and `label:` prefixes are not reproduced by the test renderer), Windows, Linux.
Open questions: the newer local-copy changes.
