#!/usr/bin/env bash
# watchdog.sh <project> <session-short-id> <budget-minutes>
# Started by dispatch.sh and reply.sh. Stops the session once it is still working after its wall-clock budget. `claude stop` keeps the conversation; work so far is in the task folder.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

PROJECT=$1 SID=$2 MIN=$3
DEADLINE=$(( $(date +%s) + MIN * 60 ))

# Only working time past the budget ends a session. A session waiting for the owner uses no tokens, so it is
# left alone however long the owner takes; the watchdog keeps watching in case it starts working again.
while :; do
  case "$(state_of "$SID")" in
    working) [ "$(date +%s)" -ge "$DEADLINE" ] && break; sleep 60 ;;
    blocked) sleep 60 ;;
    *) exit 0 ;;   # finished, stopped or gone
  esac
done

case "$(state_of "$SID")" in
  working)
    claude stop "$SID" >/dev/null 2>&1 || true
    ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "$(reg get "$PROJECT" Level)" "-" watchdog-stop "over ${MIN}m"
    if [ "$(reg get "$PROJECT" Session)" = "$SID" ]; then reg set "$PROJECT" Status=stopped; fi
    osascript -e "display notification \"$PROJECT stopped after ${MIN} min budget\" with title \"unigent watchdog\"" >/dev/null 2>&1 || true
    ;;
esac
