#!/usr/bin/env bash
# End-to-end checks for the unigent plugin with a stub `claude` CLI: setup, discover, onboard, dispatch
# (caps, trust, dormant, L3, usage guard), hooks, git guard, replies, push, pr, preferences and cleanup.
# It writes to $HOME (git config, ~/.claude.json, a test home), so run it in a container or a throwaway HOME:
#   docker run --rm -v "$PWD":/plugin:ro -e UNIGENT_TEST_ALLOW_HOME=1 debian:stable-slim bash -c \
#     'apt-get update -qq && apt-get install -y -qq git python3 npm >/dev/null && bash /plugin/tests/e2e.sh'
#   env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh        # macOS or Linux
# It type-checks the panel: run `bin/unigent typecheck` once first, and keep node on PATH (see README).
#
# The checks are in tests/e2e/<nn>-<name>.sh. The parts run at the same time, each with its own HOME, UNIGENT_HOME
# and temp folder under this HOME; UNIGENT_E2E_JOBS limits how many (default 4). Name parts to run only those.
set -u
# Never run against a real home: fail before anything is written (see tests/home-guard.sh).
bash "$(dirname "$0")/home-guard.sh" || { echo "e2e: refusing to run" >&2; exit 2; }
DIR=$(cd "$(dirname "$0")/e2e" && pwd)
JOBS=${UNIGENT_E2E_JOBS:-4}; case "$JOBS" in ''|*[!0-9]*|0) JOBS=4 ;; esac
RUN=$(mktemp -d "$HOME/e2e.XXXXXX") || exit 2
RUN=$(cd "$RUN" && pwd -P)
PARTS=()
if [ $# -gt 0 ]; then for n in "$@"; do PARTS+=("$DIR/${n%.sh}.sh"); done; else PARTS=("$DIR"/[0-9][0-9]-*.sh); fi

part() { # part <file>: run it in its own home and temp folder; its output goes to a log
  local n; n=$(basename "$1" .sh)
  mkdir -p "$RUN/$n/home" "$RUN/$n/tmp"
  ( unset UNIGENT_HOME XDG_CONFIG_HOME XDG_CACHE_HOME
    export HOME="$RUN/$n/home" TMPDIR="$RUN/$n/tmp"
    exec bash "$1" ) > "$RUN/$n.log" 2>&1
}
START=$(date +%s)
running() { jobs -rp | grep -c . || true; }   # bash 3.2 has no `wait -n`
for f in "${PARTS[@]}"; do
  while [ "$(running)" -ge "$JOBS" ]; do sleep 1; done
  part "$f" &
done
wait

pass=0 fail=0
for f in "${PARTS[@]}"; do
  n=$(basename "$f" .sh)
  echo "== $n"; cat "$RUN/$n.log"
  # a part that did not reach its last line counts as one failure
  if read -r p x < "$RUN/$n/tmp/counts" 2>/dev/null; then pass=$((pass+p)); fail=$((fail+x))
  else echo "FAIL $n did not finish"; fail=$((fail+1)); fi
done
echo "== $pass passed, $fail failed in $(( $(date +%s) - START ))s (${#PARTS[@]} parts, $JOBS at a time)"
if [ "$fail" -eq 0 ]; then rm -rf "$RUN" 2>/dev/null || true; else echo "logs and homes kept in $RUN"; fi
[ "$fail" -eq 0 ]
