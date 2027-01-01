#!/usr/bin/env bash
# autoresume.sh <project> <session-short-id> [error-label]
# Started in the background by the StopFailure or Stop hook (or by status.sh) when a task session's last turn ended
# on a transient API/network error. Waits the backoff (home file `auto-resume-delays`, default 1 3 10 minutes, so at
# most 3 attempts per task), re-checks that resuming is still right, and continues the conversation with a
# labelled note. Every attempt is a ledger row. After the last one it marks the project failed and notifies the
# owner once. The next attempt's wall-clock time is kept in .unigent/autoresume/<project>.<session>.due, so a slot missed
# while the machine slept runs on wake, and one whose worker died runs when status.sh next looks. `auto-resume: off` in the home turns it off. UNIGENT_AUTORESUME_UNIT sets the seconds per minute (tests).
set -uo pipefail
source "$(dirname "$0")/lib.sh"

PROJECT=$1 SID=$2 LABEL=${3:-network error}
UNIT=${UNIGENT_AUTORESUME_UNIT:-60}
POLL=${UNIGENT_AUTORESUME_POLL:-15}
ar() { pyx -I "$CODE/scripts/autoresume.py" "$@"; }
ar enabled || exit 0

# One worker per session: a second start (hook and status both noticing) exits.
DIR="$UNIGENT/.unigent/autoresume"; mkdir -p "$DIR"; PIDF="$DIR/$PROJECT.$SID.pid"
if [ -f "$PIDF" ] && [ "$(cat "$PIDF")" != "$$" ] && kill -0 "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null; then exit 0; fi
DUE="$DIR/$PROJECT.$SID.due"
echo $$ > "$PIDF"; trap 'rm -f "$PIDF"' EXIT

mine() { reg sget "$PROJECT" "$SID" "$1" 2>/dev/null; }   # this session's value; fails once it is not on record
TASK=$(mine "Task ID") || exit 0
LEVEL=$(mine Level); P=$(reg get "$PROJECT" Path)
read -r MODEL EFFORT BUDGET < <(level_defaults "$LEVEL") || exit 0
DELAYS=($(ar delays)); MAX=${#DELAYS[@]}
row() { ledger "$TASK" "$PROJECT" "$LEVEL" "-" "$@"; }

# Nothing will run, so the registry must not go on saying "working". Only for our own session.
failed_status() {
  case "$(mine Status)" in working|idle) reg sset "$PROJECT" "$SID" Status=failed >/dev/null ;; esac
}
# Claude Code lists a session whose turn ended on an API error as "blocked", like one that asks something.
ended_on_error() {
  local full t; full=$(full_session_id "$SID"); [ -n "$full" ] || return 1
  t=$(ls "$HOME"/.claude/projects/*/"$full".jsonl 2>/dev/null | head -1)
  [ -n "$t" ] && ar failed "$t"
}

give_up() { # give_up <why>: a clear status and one notification, once per task
  rm -f "$DUE"
  failed_status
  ar gaveup "$TASK" && return 0
  row auto-resume-gave-up "$1"
  pyx -I "$CODE/scripts/notify.py" "unigent" "$PROJECT stopped on a network error: $1. Resume it with a reply when the connection is back."
}

# Still right to resume? Never for a session that is paused, waiting for the owner, stopped (budget), already
# working again or that wrote a result. Prints the reason on stdout and fails when not.
due() {
  [ "$(mine "Task ID")" = "$TASK" ] || { echo superseded; return 1; }
  case "$(mine Status)" in
    working|idle|failed) ;;
    *) echo "status $(mine Status)"; return 1 ;;
  esac
  case "$(state_of "$SID")" in
    working) echo "session is working"; return 1 ;;
    blocked) ended_on_error || { echo "session is waiting"; return 1; } ;;
  esac
  pyx -I "$CODE/scripts/hooks/hook.py" sync "$PROJECT" "$SID" 2>/dev/null || true
  local h; h=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$PROJECT" "$SID" 2>/dev/null || true)
  if [ -f "$h/result.md" ] && ! interim_result "$h/result.md" && sed -n 's/^Status:[[:space:]]*//p' "$h/result.md" | head -1 | grep -qiE '^(done|blocked|needs)'; then echo "result written"; return 1; fi
  return 0
}
# The budget (wall clock since the task or its last follow-up started) and the usage mode end retries for good.
# spent <minutes late> <attempts so far>: a slot run late is judged at the time it was meant to run, and the first
# retry after a sleep ignores the clock, which ran on while nothing could work.
spent() {
  local m real after_sleep=0
  case "$2:$LABEL" in 0:*sleep*) after_sleep=1 ;; esac
  if [ $after_sleep = 0 ] && [ $(( $(ar age "$TASK") - $1 )) -ge "$BUDGET" ]; then echo "time budget spent"; return 0; fi
  m=$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/usage-mode" || true); real=$(pyx -I "$CODE/scripts/usage.py" --mode 2>/dev/null || echo unknown)
  case "$m $real" in *red*|*freeze*) echo "usage mode $m/$real"; return 0 ;; esac
  return 1
}

while :; do
  N=$(ar attempts "$TASK")
  if [ "$N" -ge "$MAX" ]; then give_up "gave up after $N attempts"; exit 0; fi
  # A wall-clock slot, checked in short sleeps: a single long sleep does not count the time the machine slept.
  AT=
  if read -r D_TASK D_SID D_N D_AT _ 2>/dev/null < "$DUE" && [ "$D_TASK $D_SID $D_N" = "$TASK $SID $N" ]; then AT=$D_AT; fi
  [ -n "$AT" ] || AT=$(( $(date +%s) + ${DELAYS[$N]} * UNIT ))
  echo "$TASK $SID $N $AT $LABEL" > "$DUE"
  while LEFT=$(( AT - $(date +%s) )); [ "$LEFT" -gt 0 ]; do sleep $(( LEFT < POLL ? LEFT : POLL )); done
  LATE=$(( ($(date +%s) - AT) / 60 ))
  ar enabled || { rm -f "$DUE"; row auto-resume-skipped "auto-resume off"; failed_status; exit 0; }
  if ! WHY=$(due); then
    rm -f "$DUE"
    [ "$WHY" = superseded ] || row auto-resume-skipped "$WHY"
    # A result arrived meanwhile: record what it says, or the project would stay "working".
    if [ "$WHY" = "result written" ] && [ "$(mine Status)" = working ]; then
      h=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$PROJECT" "$SID" 2>/dev/null || true)
      if sed -n 's/^Status:[[:space:]]*//p' "$h/result.md" | head -1 | grep -qi '^done'; then reg sset "$PROJECT" "$SID" Status=idle >/dev/null
      else reg sset "$PROJECT" "$SID" Status=needs-input >/dev/null; fi
    fi
    exit 0
  fi
  if WHY=$(spent "$LATE" "$N"); then row auto-resume-skipped "$WHY"; give_up "not resumed: $WHY"; exit 0; fi

  # A finished-turn process that is still open would make a resume fork a copy; stop it first (nothing is lost).
  adapter claude stop "$SID" >/dev/null 2>&1 || true
  FULL=$(full_session_id "$SID"); [ -n "$FULL" ] || { row auto-resume-failed "cannot resolve session $SID"; continue; }
  session_args "$LEVEL" "$PROJECT" "$(task_home "$P" "$TASK")"/brief*.md
  MSG="Note from the orchestrator (automatic; the owner did not write this): your last turn failed on a transient network or API error ($LABEL), not on anything you did. Continue where you were, under the same brief and rules: check your task folder and git status first, do not redo finished work."
  OUT=$(cd "$P" && adapter claude resume "$FULL" --bg --model "$MODEL" --effort "$EFFORT" --name "$PROJECT-$TASK-$LEVEL" "${SESSION_ARGS[@]}" -- "$MSG" 2>&1) \
    || { row auto-resume-failed "attempt $((N+1))/$MAX: could not resume $SID"; continue; }
  NEW=$(printf '%s\n' "$OUT" | grep -oE 'backgrounded [^ ]+ [0-9a-f]{8}' | awk '{print $3}' | head -1)
  if [ -z "$NEW" ]; then
    NEW=$(agents_json --all | pyx -I -c '
import json, sys
ss = [s for s in json.load(sys.stdin) if s.get("name") == sys.argv[1] and s.get("state") in ("working", "blocked")]
ss.sort(key=lambda s: s.get("startedAt", 0), reverse=True)
print(ss[0]["id"] if ss else "")' "$PROJECT-$TASK-$LEVEL")
  fi
  [ -n "$NEW" ] || { row auto-resume-failed "attempt $((N+1))/$MAX: resumed, session not found"; continue; }
  rm -f "$DUE"
  reg sset "$PROJECT" "$SID" Status=working Paused=- "Session=$NEW" >/dev/null
  row auto-resume "attempt $((N+1))/$MAX: $SID->$NEW ($LABEL)"
  nohup bash "$CODE/scripts/watchdog.sh" "$PROJECT" "$NEW" "$BUDGET" "$TASK" >/dev/null 2>&1 &
  disown || true
  exit 0
done
