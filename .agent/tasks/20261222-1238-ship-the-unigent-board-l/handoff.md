# Handoff
Goal: ship the live board inside the plugin, matching the approved minimal redesign.
Done: 0.3.0 to 0.3.2 (see git log), then 0.3.3: redesigned renderBoard, renderAgent, banners and helpers ported from the local copy (snapshot of 14:18), `LiveAgent.turnAt`, tests, README "Live board", CHANGELOG.
Next: decide on the two later tweaks (below) before the local copy is deleted; install 0.3.3 and look at the board in a real terminal; then follow README "Upgrading from the local copy".
Not included (made in the local copy at 14:22, hooks/register.tsx, near the end of renderAgent):
- the Box holding the message Input gains `borderStyle="round" borderColor="gray" paddingX={1}`;
- the hint becomes "opens its chat here · to come back: ← then Esc".
How to verify:
- `claude plugin validate .`, `claude plugin test .`
- `tsc -p panel` (needs `.claude-plugin/types/`; I copied the local mod's in, then removed them)
- `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`
Decisions:
- Built from the local copy with this repo's path, home, polling and press logic put back; `register` and the path code are unchanged from 0.3.2.
- The redesign replaces 0.3.1's primary "Open in main chat" Button with a plain `chat (o)`, and 0.3.2's wording in the two banners; tests updated to match.
- Added a test that only one row is expanded at a time.
- Source behaviour kept although the design rules could be read otherwise: `pause now?` and a failed result's `▲` are yellow, and failed tool lines are red.
Not tested: real terminal look, real handover, Windows, Linux.
Open questions: the two 14:22 tweaks.
