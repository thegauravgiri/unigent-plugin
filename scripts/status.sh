#!/usr/bin/env bash
# status.sh — refresh the registry from `claude agents --json --all` and the task folders, then print it.
# The orchestrator runs this instead of polling sessions or reading transcripts in its own context.
# It also runs cleanup.sh --auto, so finished, merged work is tidied up without anyone asking.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

AGENTS=$(agents_json --all)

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
    "") ;;                       # not listed (cleaned up): keep what we had
    *) if [ "$STATUS" = working ]; then NEW=idle; fi ;;
  esac
  pyx -I "$CODE/scripts/hooks/hook.py" sync "$NAME"
  RESULT="$(task_home "$PATH_" "$TASK")/result.md"
  if [ "$TASK" != "-" ] && [ -f "$RESULT" ] && [ "$NEW" != working ]; then
    RS=$(sed -n 's/^Status:[[:space:]]*//p' "$RESULT" | head -1 | tr '[:upper:]' '[:lower:]')
    case "$RS" in
      done*) NEW=idle ;;
      blocked*|needs*) NEW=needs-input ;;
    esac
    SUMMARY=$(sed -n 's/^Summary:[[:space:]]*//p' "$RESULT" | head -1 | cut -c1-80)
    if [ -n "$SUMMARY" ]; then reg set "$NAME" "Last task=$SUMMARY" >/dev/null; fi
  fi
  if [ "$NEW" = idle ] && ! has_rules "$PATH_"; then NEW=dormant; fi
  if [ "$NEW" != "$STATUS" ]; then reg set "$NAME" "Status=$NEW"; fi
done

# Housekeeping: merged leftovers go now; finished sessions after 24h idle (cleanup.sh --auto). Never unmerged work.
CLEAN=$("$CODE/scripts/cleanup.sh" --auto 2>/dev/null || true)
if [ -n "$CLEAN" ]; then printf '%s\n' "$CLEAN" | sed 's/^/cleanup: /'; fi
pyx -I "$CODE/scripts/usage.py" 2>/dev/null || true
echo "usage-mode: $(cat "$UNIGENT/usage-mode" 2>/dev/null || echo unset)   running: $(task_sessions | awk -F'\t' '$2 == "working"' | grep -c . || true)"
tr -d '\r' < "$UNIGENT/registry.md" | sed -n '/^| Project |/,/^$/p' | awk -F'|' '{printf "%-14s %-12s %-9s %-6s %s\n", $2, $4, $5, $9, $6}'
if [ -f "$UNIGENT/queue.md" ]; then echo "queued: $(grep -c '^| 20' "$UNIGENT/queue.md" || true) (queue.md)"; fi
exit 0
