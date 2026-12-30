#!/usr/bin/env bash
# close.sh <project> [--list]                     the project's open task sessions and whether each may be closed
# close.sh <project> <session> [--finished]       close one; --finished: only if its result is done or failed
# close.sh <project> --finished                   close every idle session whose result is done or failed
#
# Closing is `claude stop`: the conversation is kept, and nothing is removed. Worktrees and branches are left to
# cleanup.sh and its rules. A session that is working, waiting for input or paused is never closed, and only
# unigent's own task sessions (<project>-<task>-L<n>) are ever considered.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

usage() { sed -n '2,4p' "$0" >&2; exit 2; }
PROJECT="" WANT="" FINISHED=0 LIST=0
for a in "$@"; do
  case $a in
    --finished) FINISHED=1 ;;
    --list) LIST=1 ;;
    -*) usage ;;
    *) if [ -z "$PROJECT" ]; then PROJECT=$a; elif [ -z "$WANT" ]; then WANT=$a; else usage; fi ;;
  esac
done
[ -n "$PROJECT" ] || usage
if [ -z "$WANT" ] && [ $FINISHED = 0 ]; then LIST=1; fi
P=$(reg get "$PROJECT" Path 2>/dev/null) || die "unknown project: $PROJECT"
# a session on record may have written its result in its worktree only
pyx -I "$CODE/scripts/hooks/hook.py" sync "$PROJECT" >/dev/null 2>&1 || true

# "<id> <state> <status> <task id> <level> <session name>", tab-separated, for the open task sessions
open_sessions() {
  agents_json | pyx -I -c '
import json, os, re, sys
p, project = os.path.realpath(sys.argv[1]), sys.argv[2]
name = re.compile(re.escape(project) + r"-(\d{8}-\d{4}-.+)-(L[0-3])$")
for s in json.load(sys.stdin):
    c = os.path.realpath(s.get("cwd", "") or "/")
    m = name.match(s.get("name", ""))
    if s.get("kind") != "background" or not s.get("id") or not m or not (c == p or c.startswith(p + os.sep)):
        continue
    if s.get("state") == "stopped":
        continue
    print("\t".join([s["id"], s.get("state") or "-", s.get("status") or "-", m.group(1), m.group(2), s["name"]]))' "$P" "$PROJECT"
}

# result_status <task id>: the Status: of the newest result.md of that task, lower case; empty when there is none
result_status() {
  local f newest=""
  for f in "$(task_home "$P" "$1")/result.md" "$P/.agent/tasks/$1/result.md" "$P"/.claude/worktrees/*/.agent/tasks/"$1"/result.md; do
    [ -f "$f" ] || continue
    if [ -z "$newest" ] || [ "$f" -nt "$newest" ]; then newest=$f; fi
  done
  [ -n "$newest" ] || return 0
  sed -n 's/^Status:[[:space:]]*//p' "$newest" | head -1 | tr -d '\r' | tr '[:upper:]' '[:lower:]'
}

# judge <id> <state> <status> <task id>: sets WHY (why it must stay open, empty when it may be closed), DONE
# (1 when its result is done or failed) and TID (the task it is on now).
judge() {
  local id=$1 state=$2 status=$3 rs cur=0 STATUS="" rec_task
  TID=$4 WHY="" DONE=0
  # a follow-up keeps the session's name, so a recorded session's task and status are the registry's
  if rec_task=$(reg sget "$PROJECT" "$id" "Task ID" 2>/dev/null); then
    cur=1; [ "$rec_task" = "-" ] || TID=$rec_task; STATUS=$(reg sget "$PROJECT" "$id" Status)
  fi
  rs=$(result_status "$TID")
  case $rs in done*|failed*) DONE=1 ;; esac
  if [ "$state" = working ] || [ "$status" = busy ]; then WHY="it is working"
  elif [ $cur = 1 ] && [ "$STATUS" = paused ]; then WHY="it is paused"
  elif [ $cur = 1 ] && autoresume_pending "$PROJECT" "$id"; then WHY="it is working (an automatic retry is waiting)"
  elif [ "$status" = waiting ] || { [ $cur = 1 ] && [ "$STATUS" = needs-input ]; }; then WHY="it is waiting for input"
  elif [ $cur = 1 ] && [ "$STATUS" = working ]; then WHY="the registry still says it is working (unigent status updates it)"
  else
    case $rs in
      needs*|blocked*) WHY="it is waiting for input (its result says $rs)" ;;
      *) if [ "$state" = blocked ] && [ $DONE = 0 ]; then WHY="it is waiting for input"; fi ;;
    esac
  fi
  [ -z "$WHY" ] || DONE=0
}

close_one() { # close_one <id> <level>; uses TID from judge
  local kids
  kids=$(session_children "$1")
  if ! claude stop "$1" >/dev/null 2>&1; then
    # a listed session with no process left cannot be stopped, and does not need to be
    session_gone "$1" || die "claude stop $1 failed"
    ledger "$TID" "$PROJECT" "$2" "-" closed "$1"
    echo "already stopped (stale entry): $1"
    return 0
  fi
  ledger "$TID" "$PROJECT" "$2" "-" closed "$1"
  echo "closed: $PROJECT session $1 (task $TID). Conversation kept; its worktree and branch are untouched."
  [ -z "$kids" ] || echo "note: that also stopped its long-running processes: $kids"
}

SESSIONS=$(open_sessions)
FOUND=0 CLOSED=0
while IFS=$'\t' read -r ID STATE ST TASK LEVEL NAME <&3; do
  [ -n "$ID" ] || continue
  if [ -n "$WANT" ] && [ "$WANT" != "$ID" ] && [ "$WANT" != "$NAME" ]; then continue; fi
  FOUND=1
  judge "$ID" "$STATE" "$ST" "$TASK"
  if [ $LIST = 1 ]; then
    # <id> <may close> <finished> <why not>, read by the live panel
    printf '%s\t%s\t%s\t%s\n' "$ID" "$([ -z "$WHY" ] && echo yes || echo no)" "$([ $DONE = 1 ] && echo yes || echo no)" "$WHY"
  elif [ -n "$WANT" ]; then
    [ -z "$WHY" ] || die "not closing session $ID of $PROJECT: $WHY"
    [ $FINISHED = 0 ] || [ $DONE = 1 ] || die "not closing session $ID of $PROJECT: its result is not done or failed"
    close_one "$ID" "$LEVEL"
    exit 0
  elif [ $DONE = 1 ]; then
    close_one "$ID" "$LEVEL"; CLOSED=$((CLOSED+1))
  else
    echo "kept: $PROJECT session $ID: ${WHY:-its result is not done or failed}"
  fi
done 3<<< "$SESSIONS"

[ -z "$WANT" ] || [ $FOUND = 1 ] || die "no open task session '$WANT' of $PROJECT (only unigent's own task sessions can be closed)"
if [ $LIST = 0 ] && [ $FINISHED = 1 ] && [ -z "$WANT" ]; then echo "$PROJECT: closed $CLOSED finished session(s)"; fi
