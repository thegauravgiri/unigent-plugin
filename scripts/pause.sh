#!/usr/bin/env bash
# pause.sh <project> [session|task]
#
# A deliberate pause: stops the project's live session (with several, the one named) (`claude stop` keeps the conversation) and records
# Status=paused with the time in the registry. A pause is expected, not a failure: status keeps it paused,
# cleanup keeps the session, and the session takes no slot in the caps or the one-per-project check.
# Continue it within the hour: unigent dispatch <project> <level> <brief> --resume
set -euo pipefail
source "$(dirname "$0")/lib.sh"

[ $# -ge 1 ] && [ $# -le 2 ] || { sed -n '2,9p' "$0"; exit 1; }
PROJECT=$1 SEL=${2:-}
reg get "$PROJECT" Path >/dev/null || die "unknown project: $PROJECT"

# Live: still working or waiting on a prompt, or its process is alive and idle (it ended its turn but is open).
# live <session>: "yes", or "no <state>".
live() {
  agents_json --all | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1]:
        live = s.get("state") in ("working", "blocked") or (s.get("pid") and s.get("status") in ("idle", "waiting"))
        print("yes" if live else "no " + str(s.get("state", "unknown"))); break
else:
    print("no not listed")' "$1"
}
# Without a name: the one live session that is not finished, else the one live session, else the registry's.
if [ -n "$SEL" ]; then SHORT=$(pick_session "$PROJECT" "$SEL" "")
elif many_sessions "$PROJECT"; then
  LIVE_ALL="" OPEN=""
  while IFS=$'\t' read -r S T _ ST _ <&3; do
    [ "$ST" != paused ] && [ "$(live "$S")" = yes ] || continue
    LIVE_ALL="$LIVE_ALL$S  $T  $ST"$'\n'
    [ "$ST" = idle ] || OPEN="$OPEN$S  $T  $ST"$'\n'
  done 3<<< "$(reg sessions "$PROJECT")"
  CHOICE=${OPEN:-$LIVE_ALL}
  [ "$(printf '%s' "$CHOICE" | grep -c . || true)" -le 1 ] || die "$PROJECT has several live sessions; say which: unigent pause $PROJECT <session|task>
$(printf '%s' "$CHOICE" | sed 's/^/  /')"
  SHORT=${CHOICE%% *}; SHORT=${SHORT:-$(reg get "$PROJECT" Session)}
else SHORT=$(reg get "$PROJECT" Session); fi
if [ "$SHORT" != "-" ] && [ "$(reg sget "$PROJECT" "$SHORT" Status)" = paused ]; then
  echo "$PROJECT is already paused (since $(reg sget "$PROJECT" "$SHORT" Paused))"; exit 0
fi
if [ "$SHORT" = "-" ] && [ "$(reg get "$PROJECT" Status)" = paused ]; then echo "$PROJECT is already paused (since $(reg get "$PROJECT" Paused))"; exit 0; fi
[ "$SHORT" != "-" ] || die "$PROJECT has no session to pause"
TASK_ID=$(reg sget "$PROJECT" "$SHORT" "Task ID"); LEVEL=$(reg sget "$PROJECT" "$SHORT" Level)
LIVE=$(live "$SHORT")
[ "$LIVE" = yes ] || die "session $SHORT of $PROJECT is not running (${LIVE#no }); nothing to pause"

agent_stop "$SHORT" >/dev/null 2>&1 || die "$(tool_of "$SHORT") stop $SHORT failed"
reg sset "$PROJECT" "$SHORT" Status=paused "Paused=$(date '+%Y-%m-%d %H:%M')"
ledger "$TASK_ID" "$PROJECT" "$LEVEL" "-" paused "$SHORT"
echo "paused: $PROJECT session $SHORT stopped, conversation kept. Continue within the hour with: unigent dispatch $PROJECT $LEVEL <brief> --resume$(many_sessions "$PROJECT" && echo " --session $SHORT" || true)"
