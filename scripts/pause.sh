#!/usr/bin/env bash
# pause.sh <project>
#
# A deliberate pause: stops the project's live session (`claude stop` keeps the conversation) and records
# Status=paused with the time in the registry. A pause is expected, not a failure: status keeps it paused,
# cleanup keeps the session, and the session takes no slot in the caps or the one-per-project check.
# Continue it within the hour: unigent dispatch <project> <level> <brief> --resume
set -euo pipefail
source "$(dirname "$0")/lib.sh"

[ $# -eq 1 ] || { sed -n '2,8p' "$0"; exit 1; }
PROJECT=$1
reg get "$PROJECT" Path >/dev/null || die "unknown project: $PROJECT"
if [ "$(reg get "$PROJECT" Status)" = paused ]; then echo "$PROJECT is already paused (since $(reg get "$PROJECT" Paused))"; exit 0; fi
SHORT=$(reg get "$PROJECT" Session); TASK_ID=$(reg get "$PROJECT" "Task ID"); LEVEL=$(reg get "$PROJECT" Level)
[ "$SHORT" != "-" ] || die "$PROJECT has no session to pause"

# Live: still working or waiting on a prompt, or its process is alive and idle (it ended its turn but is open).
LIVE=$(agents_json --all | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1]:
        live = s.get("state") in ("working", "blocked") or (s.get("pid") and s.get("status") in ("idle", "waiting"))
        print("yes" if live else "no " + str(s.get("state", "unknown"))); break
else:
    print("no not listed")' "$SHORT")
[ "$LIVE" = yes ] || die "session $SHORT of $PROJECT is not running (${LIVE#no }); nothing to pause"

claude stop "$SHORT" >/dev/null 2>&1 || die "claude stop $SHORT failed"
reg set "$PROJECT" Status=paused "Paused=$(date '+%Y-%m-%d %H:%M')"
ledger "$TASK_ID" "$PROJECT" "$LEVEL" "-" paused "$SHORT"
echo "paused: $PROJECT session $SHORT stopped, conversation kept. Continue within the hour with: unigent dispatch $PROJECT $LEVEL <brief> --resume"
