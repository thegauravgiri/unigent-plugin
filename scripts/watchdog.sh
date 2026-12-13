#!/usr/bin/env bash
# watchdog.sh <project> <session-short-id> <budget-minutes>
# Started by dispatch.sh and reply.sh. Stops the session once it is still working after its wall-clock budget. `claude stop` keeps the conversation; work so far is in the task folder.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

PROJECT=$1 SID=$2 MIN=$3
DEADLINE=$(( $(date +%s) + MIN * 60 ))

# Only working time past the budget ends a session. A session waiting for the owner uses no tokens, so it is
# left alone however long the owner takes; the watchdog keeps watching in case it starts working again.
# raw_state: like state_of, but a session whose process is alive and idle counts as waiting ("blocked"):
# after asking a question it may be listed as done while it still waits for the answer.
raw_state() {
  { claude agents --json --all 2>/dev/null || echo '[]'; } | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1]:
        st = s.get("state", "unknown")
        print("blocked" if s.get("pid") and s.get("status") in ("idle", "waiting") and st != "working" else
              ("blocked" if st == "working" and s.get("status") in ("idle", "waiting") else st)); break
else:
    print("unknown")' "$1"
}

while :; do
  case "$(raw_state "$SID")" in
    working) [ "$(date +%s)" -ge "$DEADLINE" ] && break; sleep 60 ;;
    blocked) sleep 60 ;;
    *) exit 0 ;;   # finished, stopped or gone
  esac
done

# Claude Code can keep listing a session as working after its last turn. If its transcript has not changed for
# 10 minutes it is idle, not over budget: stop it quietly (nothing is lost) without an alarm.
FULL=$(full_session_id "$SID"); T=$(ls "$HOME"/.claude/projects/*/"$FULL".jsonl 2>/dev/null | head -1)
if [ -n "$T" ] && [ "$(pyx -c 'import os,sys,time;print(int(time.time()-os.path.getmtime(sys.argv[1])))' "$T")" -gt 600 ]; then
  claude stop "$SID" >/dev/null 2>&1 || true
  ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "$(reg get "$PROJECT" Level)" "-" watchdog-stop "idle after its last turn"
  exit 0
fi

case "$(raw_state "$SID")" in
  working)
    claude stop "$SID" >/dev/null 2>&1 || true
    ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "$(reg get "$PROJECT" Level)" "-" watchdog-stop "over ${MIN}m"
    if [ "$(reg get "$PROJECT" Session)" = "$SID" ]; then reg set "$PROJECT" Status=stopped; fi
    pyx -I "$CODE/scripts/notify.py" "unigent watchdog" "$PROJECT stopped after ${MIN} min budget"
    ;;
esac
