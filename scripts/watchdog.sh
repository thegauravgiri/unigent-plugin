#!/usr/bin/env bash
# watchdog.sh <project> <session-short-id> <budget-minutes> [task-id]
# Started by dispatch.sh and reply.sh. Stops the session once it is still working after its wall-clock budget. `claude stop` keeps the conversation; work so far is in the task folder.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

PROJECT=$1 SID=$2 MIN=$3 TASK=${4:-}
DEADLINE=$(( $(date +%s) + MIN * 60 ))
INTERVAL=${UNIGENT_WATCHDOG_INTERVAL:-60}
# One watchdog per session: each new one (dispatch, reply, a follow-up sent in place) records itself here, and
# an older one that finds another pid in the file exits. Otherwise the first budget, counted from the original
# dispatch, would stop a session minutes after the owner's follow-up restarted it.
WD_DIR="$UNIGENT/.unigent/watchdogs"; mkdir -p "$WD_DIR"; WD_FILE="$WD_DIR/$PROJECT.$SID.pid"
echo $$ > "$WD_FILE"
superseded() { [ "$(cat "$WD_FILE" 2>/dev/null)" != "$$" ]; }

# Only working time past the budget ends a session. A session waiting for the owner uses no tokens, so it is
# left alone however long the owner takes; the watchdog keeps watching in case it starts working again.
# raw_state: like state_of, but a session whose process is alive and idle counts as waiting ("blocked"):
# after asking a question it may be listed as done while it still waits for the answer.
# "nolist" (the listing itself did not work) is not "unknown" (it worked and the session is not in it).
raw_state() {
  local raw
  raw=$(claude agents --json --all 2>/dev/null) || { echo nolist; return; }
  printf '%s' "$raw" | pyx -I -c '
import json, sys
try:
    data = json.load(sys.stdin)
    assert isinstance(data, list)
except Exception:
    print("nolist"); sys.exit()
for s in data:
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
# mine <Column>: this session's value in the registry (the project may have others); fails once it is not on record.
mine() { reg sget "$PROJECT" "$SID" "$1" 2>/dev/null; }
# The task this watchdog was started for. Without the argument, what the registry says now.
[ -n "$TASK" ] || TASK=$(mine "Task ID" || echo -)
# The session was given another task: that dispatch started its own watchdog, with that task's budget.
moved_on() { local now; now=$(mine "Task ID") || return 1; [ "$TASK" != "-" ] && [ "$now" != "$TASK" ]; }
# Level of this watchdog's task, also once the session is no longer on record.
level_of() { mine Level || awk -F'|' -v t=" $TASK " '$4 == t && $8 == " dispatched " {l = $6} END {gsub(/ /, "", l); print (l == "" ? "-" : l)}' "$UNIGENT/ledger.md" 2>/dev/null; }
finished_quietly() {
  local tid home r age
  tid=$(mine "Task ID") || return 1; [ "$tid" != "-" ] || return 1
  pyx -I "$CODE/scripts/hooks/hook.py" sync "$PROJECT" "$SID" 2>/dev/null || true   # collect result.md from the worktree
  home=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$PROJECT" "$SID" 2>/dev/null) || return 1
  r="$home/result.md"; [ -f "$r" ] || return 1
  sed -n 's/^Status:[[:space:]]*//p' "$r" | head -1 | tr '[:upper:]' '[:lower:]' | grep -q '^done' || return 1
  age=$(pyx -c 'import os,sys,time;print(int(time.time()-os.path.getmtime(sys.argv[1])))' "$r") || return 1
  [ "$age" -ge "$GRACE" ] && [ "$(pyx -c 'import os,sys;print(int(os.path.getmtime(sys.argv[1])))' "$r")" -ge "$STARTED" ]
}
mark_finished() {
  local tid; tid=$(mine "Task ID")
  grep -q "| $tid | $PROJECT | .* | finished |" "$UNIGENT/ledger.md" 2>/dev/null || \
    ledger "$tid" "$PROJECT" "$(mine Level)" "-" finished "done"
  case "$(mine Status)" in working|needs-input) reg sset "$PROJECT" "$SID" Status=idle ;; esac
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
  ledger "$TASK" "$PROJECT" "$(level_of)" "-" watchdog-stop "$1; ${note:-no result written}"
}

# A session is given up as gone only after 3 listings that worked and did not have it; a failed listing counts for
# nothing. A listing that keeps failing cannot keep this process for ever: it ends a day after the deadline.
WAITED=0 MISSING=0
watch() { # returns 0 once the session is working past its budget; exits when there is nothing left to watch
  local state
  while :; do
    superseded && exit 0
    moved_on && exit 0
    state=$(raw_state "$SID")
    case "$state" in unknown) MISSING=$((MISSING+1)) ;; nolist) ;; *) MISSING=0 ;; esac
    case "$state" in
      working)
        if [ "$(date +%s)" -ge "$DEADLINE" ]; then
          subagents_working || return 0
          if [ $WAITED = 0 ]; then
            WAITED=1; ledger "$TASK" "$PROJECT" "$(level_of)" "-" watchdog-wait "over ${MIN}m, not stopped: subagents still working"
          fi
        fi ;;
      blocked) if finished_quietly; then mark_finished; exit 0; fi ;;
      unknown) [ $MISSING -lt 3 ] || exit 0 ;;
      nolist) [ "$(date +%s)" -lt $((DEADLINE + 86400)) ] || exit 0 ;;
      *) exit 0 ;;   # finished or stopped
    esac
    sleep "$INTERVAL"
  done
}

while :; do
  watch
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
      reg sset "$PROJECT" "$SID" Status=stopped || true
      pyx -I "$CODE/scripts/notify.py" "unigent watchdog" "$PROJECT stopped after ${MIN} min budget"
      exit 0 ;;
    nolist) sleep "$INTERVAL" ;;   # cannot tell: look again
    *) exit 0 ;;
  esac
done
