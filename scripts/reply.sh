#!/usr/bin/env bash
# reply.sh <project> "<answer>"
# Passes the owner's answer, verbatim, to the project's waiting session, which continues in the background
# from its saved conversation (same session ID where Claude Code allows; a new ID is recorded if not).
# A fresh watchdog covers it. Use only with the owner's own words.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
# reply.sh --sent <project>: record an answer the orchestrator delivered in place with SendMessage.
if [ "${1:-}" = --sent ]; then
  PROJECT=${2:?usage: reply.sh --sent <project>}
  SHORT=$(reg get "$PROJECT" Session); LEVEL=$(reg get "$PROJECT" Level); TASK_ID=$(reg get "$PROJECT" "Task ID")
  read -r _ _ BUDGET < <(level_defaults "$LEVEL") || die "registry level for $PROJECT is '$LEVEL'"
  reg set "$PROJECT" Status=working Paused=-
  ledger "$TASK_ID" "$PROJECT" "$LEVEL" "-" replied "$SHORT (message, in place)"
  nohup bash "$CODE/scripts/watchdog.sh" "$PROJECT" "$SHORT" "$BUDGET" >/dev/null 2>&1 &
  disown || true
  echo "recorded: $PROJECT session $SHORT working again in place (budget ${BUDGET}m)"
  exit 0
fi
[ $# -eq 2 ] || die 'usage: reply.sh <project> "<answer>"   |   reply.sh --sent <project>'
PROJECT=$1 ANSWER=$2
P=$(reg get "$PROJECT" Path) || die "unknown project: $PROJECT"
SHORT=$(reg get "$PROJECT" Session); LEVEL=$(reg get "$PROJECT" Level); TASK_ID=$(reg get "$PROJECT" "Task ID")
[ "$SHORT" != "-" ] || die "$PROJECT has no session"
STATE=$(state_of "$SHORT")
case "$STATE" in
  blocked|done|stopped) ;;
  working) die "$PROJECT's session $SHORT is still working; nothing to answer yet" ;;
  *) die "session $SHORT not found (state: $STATE)" ;;
esac
SID=$(full_session_id "$SHORT"); [ -n "$SID" ] || die "cannot resolve session $SHORT"
read -r MODEL EFFORT BUDGET < <(level_defaults "$LEVEL") || die "registry level for $PROJECT is '$LEVEL'"

# A waiting session whose process is still alive is answered in place with SendMessage by the orchestrator
# (no restart, same ID, warm cache): print what to send and exit 3. --restart forces the resume path.
LIVE=$(agents_json --all | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1]:
        print(s.get("name", "") if s.get("pid") and s.get("status") == "idle" else ""); break' "$SHORT")
if [ -n "$LIVE" ] && [ "${UNIGENT_REPLY_RESTART:-0}" != 1 ]; then
  echo "live: answer in place with SendMessage now"
  echo "  to: $LIVE"
  echo "  message: Reply from the owner (relayed by the orchestrator): $ANSWER"
  echo "then, once SendMessage succeeded: unigent reply --sent $PROJECT"
  echo "(or rerun with UNIGENT_REPLY_RESTART=1 to stop and resume it instead)"
  exit 3
fi

# A session that ended its turn with a question has exited (state done): `--resume <id> --bg` continues it
# under the same ID. One still holding a dialog open (blocked) is stopped first, or resume would fork a copy.
if [ "$STATE" = blocked ]; then claude stop "$SHORT" >/dev/null 2>&1 || true; fi
session_args "$LEVEL"
MSG="Reply from the owner (relayed by the orchestrator) to your last question or request:

$ANSWER

Continue the task under the same brief and rules."
OUT=$(cd "$P" && claude --resume "$SID" --bg --model "$MODEL" --effort "$EFFORT" --name "$PROJECT-$TASK_ID-$LEVEL" "${SESSION_ARGS[@]}" -- "$MSG" 2>&1) \
  || { echo "$OUT" >&2; die "could not resume $SHORT"; }
NEW=$(printf '%s\n' "$OUT" | grep -oE 'backgrounded [^ ]+ [0-9a-f]{8}' | awk '{print $3}' | head -1)
if [ -z "$NEW" ]; then   # output format changed: find the session by its name, newest first
  NEW=$(agents_json --all | pyx -I -c '
import json, sys
ss = [s for s in json.load(sys.stdin) if s.get("name") == sys.argv[1] and s.get("state") in ("working", "blocked")]
ss.sort(key=lambda s: s.get("startedAt", 0), reverse=True)
print(ss[0]["id"] if ss else "")' "$PROJECT-$TASK_ID-$LEVEL")
fi
[ -n "$NEW" ] || { echo "$OUT" >&2; die "resumed, but could not find the session again; check claude agents"; }

reg set "$PROJECT" Status=working Paused=- "Session=$NEW"
ledger "$TASK_ID" "$PROJECT" "$LEVEL" "$MODEL" replied "$SHORT->$NEW"
nohup bash "$CODE/scripts/watchdog.sh" "$PROJECT" "$NEW" "$BUDGET" >/dev/null 2>&1 &
disown || true
echo "answered $PROJECT: session $SHORT resumed as $NEW, working again (budget ${BUDGET}m)"
