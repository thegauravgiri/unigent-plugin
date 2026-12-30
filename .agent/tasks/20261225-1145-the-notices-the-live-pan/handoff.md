# Handoff
Goal: Draw the live panel's two notices as bordered boxes with a × that close easily.
Done:
- `#open` and `#switch` banners: one `bannerBox` (round cyan border, × at top right, same text). "got it" and "cancel" are replaced by ×.
- Esc closes a shown banner; the next Esc goes back as before.
- `#switch` closes on the 6s refresh when the panel's selection moved off the agent, or the agent got a new message.
- Background sessions: first body line says why the chat opens through the agent view.
- `bannerRows` counts the same pre-wrapped lines the box draws. Fetched and merged origin/main (already up to date).
Next: owner reloads the panel and checks the two notices.
Files touched: panel/register.tsx, panel/tests/{home,keys,render}.test.tsx
How to verify: `claude plugin test .`; `bin/unigent typecheck`; `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`. Negative: "the switch banner stays over a refresh, ..." (no early close) and "a refused attach outside the background gives the steps without the background line".
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- The plugin API (Claude Code 2.1.358 types) has no call to switch the agent view to a given session, so the manual steps stay.
- Claude Code tells a plugin neither which session the owner is viewing nor when they come back (`claude agents --json` has no attached field; the terminal's attach raises no event). So the banner cannot close on "came back" alone: if the owner switches, only looks, returns and touches nothing, it stays until × or Esc.
- The title stays the heading; the "runs in the background" sentence is the first line under it. It is omitted when the banner shows because `claude attach` was refused in a normal terminal.
- The buttons keep the keys `open-cancel` and `switch-ok`.
- Esc closes both banners if both are set.
Limits:
- Tested with the test kit's drawing, not looked at in the live terminal; Esc reaching the panel while a banner button has the ring is as the panel's existing key hooks do it.
- `title: where focus is unknown it rests after five quiet minutes` can exceed the 5s test timeout on a busy machine, also on the untouched code; when it does, an unhandled rejection is reported too.
Open questions:
- none
