#!/usr/bin/env bash
# housekeeping.sh <merged|cleanup> — the slow parts of `unigent status`:
#   merged   notice merged task branches (local git only, but it runs the owner's after-merge hook)
#   cleanup  cleanup.sh --auto (fetches every project)
# status.sh starts both detached and does not wait; what each one did is shown by the next status, from <home>/.unigent/housekeeping/<job>.done.*
set -uo pipefail
source "$(dirname "$0")/lib.sh"

JOB=$1
DIR="$UNIGENT/.unigent/housekeeping"; mkdir -p "$DIR"
# One of each at a time: status records this pid too, so two statuses in a row do not start two.
echo $$ > "$DIR/$JOB.pid"
trap '[ "$(cat "$DIR/$JOB.pid" 2>/dev/null)" != "$$" ] || rm -f "$DIR/$JOB.pid"' EXIT
OUT="$DIR/$JOB.running.$$"
case $JOB in
  merged) pyx -I "$CODE/scripts/livechg.py" scan 2>/dev/null || true ;;
  cleanup) "$CODE/scripts/cleanup.sh" --auto 2>/dev/null | sed 's/^/cleanup: /' || true ;;
esac > "$OUT"
mv "$OUT" "$DIR/$JOB.done.$(date +%s).$$"   # only a finished file is ever shown
