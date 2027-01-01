#!/usr/bin/env bash
# status.sh — refresh the registry from `claude agents --json --all` and the task folders, then print it.
# The orchestrator runs this instead of polling sessions or reading transcripts in its own context.
# It also starts housekeeping.sh (cleanup.sh --auto), so finished, merged work is tidied up without anyone asking.
# Slow work never holds it up: housekeeping runs detached and its last finished result is printed with its time;
# fetches and build lookups have time limits.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

# A session may be called gone only when Claude Code really answered without it: the call's exit status is taken
# here, and status.py checks that the answer is a list.
ANSWERED=1
RAW=$(agents_raw --all) || ANSWERED=0
LIVE=$(agents_raw) || LIVE='[]'   # without --all: what `running:` counts

# Retries already waiting. Checked here: a Git Bash pid means nothing to a Windows Python.
PENDING=()
for f in "$UNIGENT"/.unigent/autoresume/*.pid; do
  f=${f##*/}; f=${f%.pid}
  if autoresume_pending "${f%.*}" "${f##*.}"; then PENDING+=("$f"); fi
done

# Everything Python does for a status is in one process (status.py): refresh the registry, then print it.
E=é; CHARS=$(( ${#E} == 1 ))   # does this locale's `cut -c` count characters or bytes
# The table wraps to a real terminal; piped output (the orchestrator, the tests) stays one line per project.
if [ -z "${COLUMNS:-}" ] && [ -t 1 ]; then COLUMNS=$(tput cols 2>/dev/null || echo 0); fi
export COLUMNS=${COLUMNS:-0}
TAIL=""
status_py() { # status_py <refresh|print|all>: collects what to print in TAIL and starts the retries it asks for
  local out line name sid label
  out=$(printf '%s\0%s' "$RAW" "$LIVE" | pyx -I "$CODE/scripts/status.py" "$1" "$ANSWERED" "$CHARS" ${PENDING[@]+"${PENDING[@]}"})
  while IFS= read -r line; do
    case "$line" in
      $'\036'*)
        IFS=$'\t' read -r _ name sid label <<< "$line"
        UNIGENT_HOME=$UNIGENT nohup bash "$CODE/scripts/autoresume.sh" "$name" "$sid" "$label" >/dev/null 2>&1 & ;;
      *) TAIL+="$line"$'\n' ;;
    esac
  done <<< "$out"
}
WAIT=${UNIGENT_STATUS_WAIT:-0}   # seconds to wait for this run's jobs; by default none
# Waiting for the jobs can change the registry, so only then is it printed by a second process, after them.
if [ "$WAIT" -gt 0 ]; then status_py refresh; TAIL=""; else status_py all; fi

# Housekeeping: merged branches are noticed (merged.txt, ledger row, after-merge hook), merged leftovers go, and
# finished sessions after 24h idle (cleanup.sh --auto; never unmerged work). Cleanup fetches every project and the
# hook is the owner's own, so both run detached: status waits briefly and otherwise says what is still running.
HK="$UNIGENT/.unigent/housekeeping"; mkdir -p "$HK"
# A pid file can outlive its process (a crash, a restart) and the number be reused: the command is checked too.
# Where ps cannot show it (Git Bash), a live pid is taken at its word.
running_job() { # running_job <job> <pid>
  local args
  [ -n "$2" ] && kill -0 "$2" 2>/dev/null || return 1
  args=$(ps -p "$2" -o args= 2>/dev/null) || return 0
  case "$args" in *"housekeeping.sh $1"*) return 0 ;; *) return 1 ;; esac
}
start_job() { # start_job <job>: prints the pid of the running one, starting it if there is none
  local pid; pid=$(cat "$HK/$1.pid" 2>/dev/null || true)
  if ! running_job "$1" "$pid"; then
    nohup bash "$CODE/scripts/housekeeping.sh" "$1" >/dev/null 2>&1 &
    pid=$!; echo "$pid" > "$HK/$1.pid"
  fi
  echo "$pid"
}
# Each finished run that said something is printed once, with its time; otherwise only when the last one finished.
show_job() { # show_job <job> <pid> <what>
  local f t shown=0
  while kill -0 "$2" 2>/dev/null && [ "$(date +%s)" -lt "$END" ]; do sleep 0.2; done
  for f in "$HK/$1".done.*; do
    [ -f "$f" ] || continue
    t=${f##*.done.}; t=${t%%.*}
    if [ -s "$f" ]; then echo "$1, finished $(clock "$t"):"; cat "$f"; shown=1; fi
    echo "$t" > "$HK/$1.last"; rm -f "$f"
  done
  if [ "$WAIT" -gt 0 ] && kill -0 "$2" 2>/dev/null; then
    echo "skipped: $3 still running after ${WAIT}s; it continues in the background and a later status shows what it did"
  elif [ $shown = 0 ] && [ -f "$HK/$1.last" ]; then
    echo "$1: last finished $(clock "$(cat "$HK/$1.last")"), nothing to report"
  elif [ $shown = 0 ]; then
    echo "$1: running in the background; a later status shows what it did"
  fi
}
clock() { # clock <epoch>: GNU date takes -d @n, BSD date takes -r n
  if date --version >/dev/null 2>&1; then date -d "@$1" '+%Y-%m-%d %H:%M'; else date -r "$1" '+%Y-%m-%d %H:%M'; fi
}
MERGED=$(start_job merged); CLEANING=$(start_job cleanup)
END=$(( $(date +%s) + WAIT ))
show_job merged "$MERGED" "the merge check (and after-merge hook) is"
show_job cleanup "$CLEANING" "cleanup is"
if [ "$WAIT" -gt 0 ]; then status_py print; fi
printf '%s' "$TAIL"
exit 0
