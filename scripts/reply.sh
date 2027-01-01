#!/usr/bin/env bash
# reply.sh <project> "<answer>" [--session <session|task>] [--context "<facts>" | --context-file F] [--checks light|full]
# Passes the owner's answer, verbatim, to the project's waiting session, which continues in the background
# from its saved conversation (same session ID where Claude Code allows; a new ID is recorded if not).
# A fresh watchdog covers it. The answer is only ever the owner's own words. Facts the orchestrator has
# verified go in --context: they are sent as a separate, labelled part and recorded next to the reply in
# the task folder (replies.md), so owner words and orchestrator facts can be told apart later.
# --checks light adds one line asking for proportionate verification of a small follow-up; without it (or with
# full) the message is exactly as before.
# With several open sessions, the one that is waiting is answered; if more than one waits, --session names it.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
# reply.sh --sent <project> [session]: record an answer the orchestrator delivered in place with SendMessage.
if [ "${1:-}" = --sent ]; then
  PROJECT=${2:?usage: reply.sh --sent <project> [session]}
  SHORT=$(pick_session "$PROJECT" "${3:-}" "needs-input failed")
  LEVEL=$(reg sget "$PROJECT" "$SHORT" Level || reg get "$PROJECT" Level); TASK_ID=$(reg sget "$PROJECT" "$SHORT" "Task ID" || reg get "$PROJECT" "Task ID")
  read -r _ _ BUDGET < <(level_defaults "$LEVEL") || die "registry level for $PROJECT is '$LEVEL'"
  if [ "$SHORT" = "-" ]; then reg set "$PROJECT" Status=working Paused=-; else reg sset "$PROJECT" "$SHORT" Status=working Paused=-; fi
  ledger "$TASK_ID" "$PROJECT" "$LEVEL" "-" replied "$SHORT (message, in place)"
  nohup bash "$CODE/scripts/watchdog.sh" "$PROJECT" "$SHORT" "$BUDGET" "$TASK_ID" >/dev/null 2>&1 &
  disown || true
  echo "recorded: $PROJECT session $SHORT working again in place (budget ${BUDGET}m)"
  exit 0
fi
USAGE='usage: reply.sh <project> "<answer>" [--context "<facts>" | --context-file F] [--checks light|full] [--session <session|task>]   |   reply.sh --sent <project> [session]'
ARGS=() CONTEXT="" HAVE_CTX=0 CHECKS=full SEL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --context) [ $# -ge 2 ] || die "$USAGE"; CONTEXT=$2; HAVE_CTX=1; shift 2 ;;
    --context-file) [ $# -ge 2 ] || die "$USAGE"; [ -f "$2" ] || die "no such context file: $2"; CONTEXT=$(cat "$2"); HAVE_CTX=1; shift 2 ;;
    --checks) [ $# -ge 2 ] || die "$USAGE"; case "$2" in light|full) CHECKS=$2 ;; *) die "--checks takes light or full, not '$2'" ;; esac; shift 2 ;;
    --session) [ $# -ge 2 ] || die "$USAGE"; SEL=$2; shift 2 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
[ ${#ARGS[@]} -eq 2 ] || die "$USAGE"
PROJECT=${ARGS[0]} ANSWER=${ARGS[1]}
[ "$HAVE_CTX" = 0 ] || [ -n "${CONTEXT//[[:space:]]/}" ] || HAVE_CTX=0
P=$(reg get "$PROJECT" Path) || die "unknown project: $PROJECT"
SHORT=$(pick_session "$PROJECT" "$SEL" "needs-input failed")
[ "$SHORT" != "-" ] || die "$PROJECT has no session"
LEVEL=$(reg sget "$PROJECT" "$SHORT" Level); TASK_ID=$(reg sget "$PROJECT" "$SHORT" "Task ID")
STATE=$(state_of "$SHORT")
TOOL=$(tool_of "$SHORT")
[ "$TOOL" = claude ] || adapter "$TOOL" available || die "$TOOL is not available on this machine; nothing was launched"
[ "$TOOL:$STATE" != agy:failed ] || STATE=done   # a run that died can be answered: the conversation is still there
case "$STATE" in
  blocked|done|stopped) ;;
  working) die "$PROJECT's session $SHORT is still working; nothing to answer yet" ;;
  *) die "session $SHORT not found (state: $STATE)" ;;
esac
SID=$(full_session_id "$SHORT"); [ -n "$SID" ] || die "cannot resolve session $SHORT"
read -r MODEL EFFORT BUDGET < <(level_defaults "$LEVEL") || die "registry level for $PROJECT is '$LEVEL'"

# The checks part, empty unless --checks light. Same wording as the brief's Checks: light rule in dispatch.sh.
CHK_PART=""
[ "$CHECKS" != light ] || CHK_PART="Checks: light for this follow-up. Verify it in proportion: run the build or a syntax check, plus one targeted check of the behaviour you changed. Do not run full screenshot sets, Lighthouse or multi-format regeneration unless the change touches them."

# The context part, empty without --context so the message stays exactly as before.
CTX_PART=""
if [ "$HAVE_CTX" = 1 ]; then
  CTX_PART="Context checked by the orchestrator (facts, not the owner's decision): $CONTEXT"
  # Record both parts apart; secret-looking values are masked before anything is written.
  TH=$(task_home "$P" "$TASK_ID")
  if [ -d "$TH" ]; then
    {
      printf '## %s %s\n\nOwner (verbatim):\n\n%s\n\nOrchestrator context (facts, not the owner'"'"'s decision):\n\n%s\n\n' "$(today)" "$(date +%H:%M)" "$ANSWER" "$CONTEXT"
    } | sed -E 's/(sk-|ghp_|gho_|xox[bap]-|AKIA)[A-Za-z0-9_-]{8,}/\1****/g; s/((password|passwd|secret|token|api[_-]?key)[ \t]*[:=][ \t]*)[^ \t]+/\1****/Ig' >> "$TH/replies.md"
  fi
fi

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
  [ -z "$CTX_PART" ] || { echo; echo "  $CTX_PART"; }
  [ -z "$CHK_PART" ] || { echo; echo "  $CHK_PART"; }
  echo "then, once SendMessage succeeded: unigent reply --sent $PROJECT$(many_sessions "$PROJECT" && echo " $SHORT" || true)"
  echo "(or rerun with UNIGENT_REPLY_RESTART=1 to stop and resume it instead)"
  exit 3
fi

if [ "$TOOL" = agy ]; then   # no live messaging: the conversation is resumed in a new, equally guarded run
  TH=$(task_home "$P" "$TASK_ID")
  WT=$(cat "$TH/worktree.txt" 2>/dev/null || true)
  [ -d "$WT" ] || die "the worktree of task $TASK_ID is gone; dispatch a new task"
  MODEL=$(pyx -I "$CODE/scripts/agy.py" get "$SHORT" model); MODEL=${MODEL:-default}
  MSG="Reply from the owner (relayed by the orchestrator) to your last question or request:

$ANSWER
${CTX_PART:+
$CTX_PART
}${CHK_PART:+
$CHK_PART
}
Continue the task under the same brief and rules, and write result.md and handoff.md again when done. This session still cannot push or deploy."
  retire_result "$TH" "$WT" "$TASK_ID"
  NEW=$(printf '%s' "$MSG" | agy_launch "$PROJECT-$TASK_ID-$LEVEL" "$WT" "$TH" "$BUDGET" "$MODEL" default "$SID" "$PROJECT") \
    || die "could not resume $SHORT"
  reg sset "$PROJECT" "$SHORT" Status=working Paused=- "Session=$NEW"
  ledger "$TASK_ID" "$PROJECT" "$LEVEL" "$MODEL" replied "$SHORT->$NEW${CTX_PART:+ (with orchestrator context)}${CHK_PART:+ (checks light)}"
  pyx -I "$CODE/scripts/agy.py" registered "$NEW"
  nohup bash "$CODE/scripts/watchdog.sh" "$PROJECT" "$NEW" "$BUDGET" "$TASK_ID" >/dev/null 2>&1 &
  disown || true
  echo "answered $PROJECT: agy session $SHORT resumed, working again (budget ${BUDGET}m)"
  exit 0
fi

# A session that ended its turn with a question has exited (state done): `--resume <id> --bg` continues it
# under the same ID. One still holding a dialog open (blocked) is stopped first, or resume would fork a copy.
if [ "$STATE" = blocked ]; then adapter claude stop "$SHORT" >/dev/null 2>&1 || true; fi
TH=$(task_home "$P" "$TASK_ID")
session_args "$LEVEL" "$PROJECT" "$TH"/brief*.md   # a skill the brief names stays available
MSG="Reply from the owner (relayed by the orchestrator) to your last question or request:

$ANSWER
${CTX_PART:+
$CTX_PART
}${CHK_PART:+
$CHK_PART
}
Continue the task under the same brief and rules."
OUT=$(cd "$P" && adapter claude resume "$SID" --bg --model "$MODEL" --effort "$EFFORT" --name "$PROJECT-$TASK_ID-$LEVEL" "${SESSION_ARGS[@]}" -- "$MSG" 2>&1) \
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

reg sset "$PROJECT" "$SHORT" Status=working Paused=- "Session=$NEW"
ledger "$TASK_ID" "$PROJECT" "$LEVEL" "$MODEL" replied "$SHORT->$NEW${CTX_PART:+ (with orchestrator context)}${CHK_PART:+ (checks light)}"
nohup bash "$CODE/scripts/watchdog.sh" "$PROJECT" "$NEW" "$BUDGET" "$TASK_ID" >/dev/null 2>&1 &
disown || true
echo "answered $PROJECT: session $SHORT resumed as $NEW, working again (budget ${BUDGET}m)"
