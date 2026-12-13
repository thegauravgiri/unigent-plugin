#!/usr/bin/env bash
# reply.sh <project> "<answer>"
# Passes the owner's answer, verbatim, to the project's waiting session and lets it continue in the
# background. A waiting background session cannot take a message while its process runs, so it is stopped
# (its conversation is kept) and resumed with the answer as the next message. The resumed session gets a
# new short ID, which is recorded; a fresh watchdog covers it. Use only with the owner's own words.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
[ $# -eq 2 ] || die 'usage: reply.sh <project> "<answer>"'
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

if [ "$STATE" != stopped ]; then claude stop "$SHORT" >/dev/null 2>&1 || true; fi
session_args "$LEVEL"
MSG="Reply from the owner (relayed by the orchestrator) to your last question or request:

$ANSWER

Continue the task under the same brief and rules."
OUT=$(cd "$P" && claude --resume "$SID" --bg --model "$MODEL" --effort "$EFFORT" --name "$PROJECT-$TASK_ID-$LEVEL" "${SESSION_ARGS[@]}" -- "$MSG" 2>&1) \
  || { echo "$OUT" >&2; die "could not resume $SHORT"; }
NEW=$(printf '%s\n' "$OUT" | grep -oE 'backgrounded [^ ]+ [0-9a-f]{8}' | awk '{print $3}' | head -1)
[ -n "$NEW" ] || { echo "$OUT" >&2; die "could not read the new session id"; }

reg set "$PROJECT" Status=working "Session=$NEW"
ledger "$TASK_ID" "$PROJECT" "$LEVEL" "$MODEL" replied "$SHORT->$NEW"
nohup "$CODE/scripts/watchdog.sh" "$PROJECT" "$NEW" "$BUDGET" >/dev/null 2>&1 &
disown || true
echo "answered $PROJECT: session $SHORT resumed as $NEW, working again (budget ${BUDGET}m)"
