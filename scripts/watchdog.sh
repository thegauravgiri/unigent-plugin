#!/usr/bin/env bash
# watchdog.sh <project> <session-short-id> <budget-minutes>
# Started by dispatch.sh and reply.sh. Stops the session once it is still working after its wall-clock budget. `claude stop` keeps the conversation; work so far is in the task folder.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

PROJECT=$1 SID=$2 MIN=$3
DEADLINE=$(( $(date +%s) + MIN * 60 ))
INTERVAL=${UNIGENT_WATCHDOG_INTERVAL:-60}
# One watchdog per project: each new one (dispatch, reply, a follow-up sent in place) records itself here, and
# an older one that finds another pid in the file exits. Otherwise the first budget, counted from the original
# dispatch, would stop a session minutes after the owner's follow-up restarted it.
WD_DIR="$UNIGENT/.unigent/watchdogs"; mkdir -p "$WD_DIR"; WD_FILE="$WD_DIR/$PROJECT.pid"
echo $$ > "$WD_FILE"
superseded() { [ "$(cat "$WD_FILE" 2>/dev/null)" != "$$" ]; }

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

# A session that wrote its result and then sat idle (its process alive, so it still looks like it waits) is
# finished, not waiting. Once result.md says done and has been quiet for a grace period, record it: the project
# goes idle, the ledger gets its "finished" row if the Stop hook never wrote one, and the watchdog ends, so
# nothing keeps the project "working" or its slot for hours. A "needs input" result is a real wait: left alone.
GRACE=${UNIGENT_WATCHDOG_GRACE:-120}
STARTED=$(date +%s)   # only a result written after this watchdog began counts: dispatch, reply and follow-ups each start one, so an older done result is not this turn's
finished_quietly() {
  local tid home r age
  [ "$(reg get "$PROJECT" Session)" = "$SID" ] || return 1
  tid=$(reg get "$PROJECT" "Task ID"); [ "$tid" != "-" ] || return 1
  pyx -I "$CODE/scripts/hooks/hook.py" sync "$PROJECT" 2>/dev/null || true   # collect result.md from the worktree
  home=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$PROJECT" 2>/dev/null) || return 1
  r="$home/result.md"; [ -f "$r" ] || return 1
  sed -n 's/^Status:[[:space:]]*//p' "$r" | head -1 | tr '[:upper:]' '[:lower:]' | grep -q '^done' || return 1
  age=$(pyx -c 'import os,sys,time;print(int(time.time()-os.path.getmtime(sys.argv[1])))' "$r") || return 1
  [ "$age" -ge "$GRACE" ] && [ "$(pyx -c 'import os,sys;print(int(os.path.getmtime(sys.argv[1])))' "$r")" -ge "$STARTED" ]
}
mark_finished() {
  local tid; tid=$(reg get "$PROJECT" "Task ID")
  grep -q "| $tid | $PROJECT | .* | finished |" "$UNIGENT/ledger.md" 2>/dev/null || \
    ledger "$tid" "$PROJECT" "$(reg get "$PROJECT" Level)" "-" finished "done"
  case "$(reg get "$PROJECT" Status)" in working|needs-input) reg set "$PROJECT" Status=idle ;; esac
}

# A lead waiting on a subagent writes nothing to its own transcript, so it looks idle. Subagents write to
# <session>/subagents/**/*.jsonl next to it: one written lately means work is going on. The window is longer than
# the longest tool call (10 minutes), during which a transcript does not change either.
SUB_MIN=${UNIGENT_WATCHDOG_SUBAGENT_MIN:-15}
subagents_working() {
  local full; full=$(full_session_id "$SID"); [ -n "$full" ] || return 1
  [ -n "$(find "$HOME"/.claude/projects/*/"$full"/subagents -name '*.jsonl' -mmin -"$SUB_MIN" 2>/dev/null | head -1)" ]
}
# Before a stop: keep the result this turn wrote, or write an interim one (hook.py), so the work is not silent.
stop_session() { # stop_session <why, for the ledger>
  local note
  note=$(pyx -I "$CODE/scripts/hooks/hook.py" interim "$PROJECT" "$SID" "$STARTED" "$1" 2>/dev/null || true)
  claude stop "$SID" >/dev/null 2>&1 || true
  ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "$(reg get "$PROJECT" Level)" "-" watchdog-stop "$1; ${note:-no result written}"
}

WAITED=0
while :; do
  superseded && exit 0
  case "$(raw_state "$SID")" in
    working)
      if [ "$(date +%s)" -ge "$DEADLINE" ]; then
        subagents_working || break
        if [ $WAITED = 0 ]; then
          WAITED=1; ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "$(reg get "$PROJECT" Level)" "-" watchdog-wait "over ${MIN}m, not stopped: subagents still working"
        fi
      fi
      sleep "$INTERVAL" ;;
    blocked) if finished_quietly; then mark_finished; exit 0; fi; sleep "$INTERVAL" ;;
    *) exit 0 ;;   # finished, stopped or gone
  esac
done

superseded && exit 0
# Claude Code can keep listing a session as working after its last turn. If its transcript has not changed for
# 10 minutes it is idle, not over budget: stop it quietly (nothing is lost) without an alarm.
FULL=$(full_session_id "$SID"); T=$(ls "$HOME"/.claude/projects/*/"$FULL".jsonl 2>/dev/null | head -1)
if [ -n "$T" ] && [ "$(pyx -c 'import os,sys,time;print(int(time.time()-os.path.getmtime(sys.argv[1])))' "$T")" -gt 600 ]; then
  stop_session "idle after its last turn (over ${MIN}m, transcript unchanged for 10m, no subagent working)"
  exit 0
fi

case "$(raw_state "$SID")" in
  working)
    stop_session "over ${MIN}m"
    if [ "$(reg get "$PROJECT" Session)" = "$SID" ]; then reg set "$PROJECT" Status=stopped; fi
    pyx -I "$CODE/scripts/notify.py" "unigent watchdog" "$PROJECT stopped after ${MIN} min budget"
    ;;
esac
