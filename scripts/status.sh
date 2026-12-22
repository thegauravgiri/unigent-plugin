#!/usr/bin/env bash
# status.sh — refresh the registry from `claude agents --json --all` and the task folders, then print it.
# The orchestrator runs this instead of polling sessions or reading transcripts in its own context.
# It also starts housekeeping.sh (cleanup.sh --auto), so finished, merged work is tidied up without anyone asking.
# Slow network work never holds it up: fetches and build lookups have time limits, and what was skipped is printed.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

# agents_json turns a failed call into an empty list, so the raw call is checked here: a session may be called
# gone only when Claude Code really answered without it.
ANSWERED=1
RAW=$(claude agents --json --all 2>/dev/null) || ANSWERED=0
printf '%s' "$RAW" | pyx -I -c 'import json, sys; sys.exit(not isinstance(json.load(sys.stdin), list))' 2>/dev/null || ANSWERED=0
AGENTS=$(if [ $ANSWERED = 1 ]; then printf '%s' "$RAW"; else echo '[]'; fi | normalize_agents)

reg list | while IFS=$'\t' read -r NAME PATH_ STATUS SID TASK GROUP; do
  [ "$SID" = "-" ] && continue
  STATE=$(printf '%s' "$AGENTS" | pyx -I -c '
import json, sys
sid = sys.argv[1]
for s in json.load(sys.stdin):
    if s.get("id") == sid or s.get("sessionId", "").startswith(sid):
        print(s.get("state", "")); break' "$SID")
  NEW=$STATUS
  case "$STATE" in
    working) NEW=working ;;
    blocked) NEW=needs-input ;;
    failed) NEW=failed ;;
    stopped) if [ "$STATUS" = working ] || [ "$STATUS" = needs-input ]; then NEW=stopped; fi ;;
    "") # not listed (removed or cleaned up): a result file below still decides; otherwise it did not finish
      if [ $ANSWERED = 1 ] && [ "$STATUS" = working ]; then NEW=stopped; fi ;;
    *) if [ "$STATUS" = working ]; then NEW=idle; fi ;;
  esac
  # Failed stays failed: a session that ended on an API error is listed as blocked, but it asks nothing.
  if [ "$STATUS" = failed ] && [ "$NEW" = needs-input ]; then NEW=failed; fi
  # A pause is on purpose: whatever the listing says (stopped, gone), it stays paused until the session works again.
  if [ "$STATUS" = paused ] && [ "$NEW" != working ]; then NEW=paused; fi
  pyx -I "$CODE/scripts/hooks/hook.py" sync "$NAME"
  RESULT="$(task_home "$PATH_" "$TASK")/result.md"
  # An interim result the watchdog wrote is not the session's own: the status stays what it is (stopped).
  if [ "$TASK" != "-" ] && [ -f "$RESULT" ] && ! interim_result "$RESULT" && [ "$NEW" != working ] && [ "$NEW" != paused ]; then
    RS=$(sed -n 's/^Status:[[:space:]]*//p' "$RESULT" | head -1 | tr '[:upper:]' '[:lower:]')
    case "$RS" in
      done*) NEW=idle ;;
      blocked*|needs*) NEW=needs-input ;;
    esac
    SUMMARY=$(sed -n 's/^Summary:[[:space:]]*//p' "$RESULT" | head -1 | cut -c1-80)
    if [ -n "$SUMMARY" ]; then reg set "$NAME" "Last task=$SUMMARY" >/dev/null; fi
  fi
  if [ "$NEW" = idle ] && ! has_rules "$PATH_"; then NEW=dormant; fi
  # A session that ended without a result because its last turn failed on an API error (a hook may have missed it):
  # retried when transient, failed when not. While a retry waits, the project keeps its working status.
  if [ "$STATUS" = working ] && [ "$NEW" != working ]; then
    if autoresume_pending "$NAME"; then
      NEW=$STATUS
    elif [ "$TASK" != "-" ] && { [ ! -f "$RESULT" ] || interim_result "$RESULT" || ! grep -qiE '^Status:[[:space:]]*(done|blocked|needs)' "$RESULT"; }; then
      RETRY=0; LBL=
      pyx -I "$CODE/scripts/autoresume.py" enabled && ! pyx -I "$CODE/scripts/autoresume.py" gaveup "$TASK" && RETRY=1
      # A retry whose worker died (restart, shutdown) left its slot behind: run it now.
      if [ $RETRY = 1 ] && read -r D_TASK D_SID _ _ D_LBL 2>/dev/null < "$UNIGENT/.unigent/autoresume/$NAME.due" && [ "$D_TASK $D_SID" = "$TASK $SID" ]; then
        LBL=$D_LBL
      elif [ "$STATE" = done -o "$STATE" = failed -o "$STATE" = blocked ]; then
        TR=$(ls "$HOME"/.claude/projects/*/"$(printf '%s' "$AGENTS" | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1]:
        print(s.get("sessionId", "")); break' "$SID")".jsonl 2>/dev/null | head -1 || true)
        if [ -n "$TR" ] && pyx -I "$CODE/scripts/autoresume.py" failed "$TR"; then
          if [ $RETRY = 1 ] && pyx -I "$CODE/scripts/autoresume.py" scan "$TR"; then
            LBL=$(pyx -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import autoresume; print(autoresume.kind(autoresume.last_turn_text(sys.argv[2])))' "$CODE/scripts" "$TR")
          else
            NEW=failed
            ledger "$TASK" "$NAME" "$(reg get "$NAME" Level)" "-" turn-failed "api error, not retried"
          fi
        fi
      fi
      if [ -n "$LBL" ]; then
        UNIGENT_HOME=$UNIGENT nohup bash "$CODE/scripts/autoresume.sh" "$NAME" "$SID" "$LBL" >/dev/null 2>&1 &
        NEW=$STATUS
      fi
    fi
  fi
  if [ "$NEW" != "$STATUS" ]; then
    reg set "$NAME" "Status=$NEW"
    if [ "$STATUS" = paused ]; then reg set "$NAME" Paused=- >/dev/null; fi
  fi
done

# Housekeeping: merged branches are noticed (merged.txt, ledger row, after-merge hook), merged leftovers go, and
# finished sessions after 24h idle (cleanup.sh --auto; never unmerged work). Cleanup fetches every project and the
# hook is the owner's own, so both run detached: status waits briefly and otherwise says what is still running.
HK="$UNIGENT/.unigent/housekeeping"; mkdir -p "$HK"
WAIT=${UNIGENT_STATUS_WAIT:-5}
start_job() { # start_job <job>: prints the pid of the running one, starting it if there is none
  local pid; pid=$(cat "$HK/$1.pid" 2>/dev/null || true)
  if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
    nohup bash "$CODE/scripts/housekeeping.sh" "$1" >/dev/null 2>&1 &
    pid=$!; echo "$pid" > "$HK/$1.pid"
  fi
  echo "$pid"
}
show_job() { # show_job <job> <pid> <what>: wait until the shared deadline, then print what it finished
  local f
  while kill -0 "$2" 2>/dev/null && [ "$(date +%s)" -lt "$END" ]; do sleep 0.2; done
  for f in "$HK/$1".done.*; do
    [ -f "$f" ] || continue
    cat "$f"; rm -f "$f"
  done
  if kill -0 "$2" 2>/dev/null; then
    echo "skipped: $3 still running after ${WAIT}s; it continues in the background and a later status shows what it did"
  fi
}
MERGED=$(start_job merged); CLEANING=$(start_job cleanup)
END=$(( $(date +%s) + WAIT ))
show_job merged "$MERGED" "the merge check (and after-merge hook) is"
show_job cleanup "$CLEANING" "cleanup is"
pyx -I "$CODE/scripts/usage.py" 2>/dev/null || true
echo "usage-mode: $(cat "$UNIGENT/usage-mode" 2>/dev/null || echo unset)   running: $(task_sessions | awk -F'\t' '$2 == "working"' | grep -c . || true)"
tr -d '\r' < "$UNIGENT/registry.md" | sed -n '/^| Project |/,/^$/p' | awk -F'|' '{printf "%-14s %-12s %-9s %-6s %s\n", $2, $4, $5, $9, $6}'
if [ -f "$UNIGENT/queue.md" ]; then echo "queued: $(grep -c '^| 20' "$UNIGENT/queue.md" || true) (queue.md)"; fi
pyx -I "$CODE/scripts/livechg.py" list 2>/dev/null || true
exit 0
