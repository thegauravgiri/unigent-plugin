#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 96-status-speed
# Status on a home the size of a real one. Time depends on the machine and its load, so what is guarded is the cause:
# how many times one status call starts Python.
. "$(dirname "$0")/common.sh"
"$U" setup ~/uhome --roots ~/dev >/dev/null
export UNIGENT_BIG_HOME=$HOME/uhome; . "$(dirname "$0")/big-home.sh"

# A copy of the plugin whose background jobs do nothing, so only status's own Python starts are counted.
cp -R "$P" "$E2T/plugin"; printf '#!/usr/bin/env bash\n' > "$E2T/plugin/scripts/housekeeping.sh"; U="$E2T/plugin/bin/unigent"
mkdir -p "$E2T/shim"; PY=$(command -v python3)
printf '#!/bin/sh\necho start >> "%s/starts"\nexec "%s" "$@"\n' "$E2T" "$PY" > "$E2T/shim/python3"; chmod +x "$E2T/shim/python3"
export PATH="$E2T/shim:$PATH"; unset UNIGENT_PY
"$U" reg list >/dev/null   # py.sh tries a new python3 once and remembers it
counted() { : > "$E2T/starts"; "$@" $U status > "$E2T/s" 2>&1; }
starts() { wc -l < "$E2T/starts" | tr -d ' '; }

counted env -u UNIGENT_STATUS_WAIT
check "speed: one Python start for a status that updates 38 sessions" "test $(starts) = 1"
counted env -u UNIGENT_STATUS_WAIT
check "speed: one Python start when nothing changed" "test $(starts) = 1"
counted env UNIGENT_STATUS_WAIT=5
check "speed: two when status waits for its jobs" "test $(starts) = 2"

row() { grep -qE "^ $1 +$2 " "$E2T/s"; }
also() { grep -q "^also open on $1: session $2 · ◆ Claude Code · L. · $3 " "$E2T/s"; }
check "big home: all 16 projects are in the table" "test \$(grep -c '^ proj' $E2T/s) = 16"
check "big home: waiting sessions show as needs-input" "also proj00 b1000001 needs-input && also proj02 b1000008 needs-input"
check "big home: a paused session stays paused" "also proj00 b1000002 paused"
check "big home: failed sessions show as failed" "row proj01 failed && row proj02 failed && also proj10 b1000027 failed"
check "big home: every open session of a project is listed" "row proj00 working && test \$(grep -c '^also open on proj00:' $E2T/s) = 2"
check "big home: a finished session's summary is in the table, cut to 80" "row proj09 idle && grep -q '^ proj09 .*built it, naïve café xxx' $E2T/s && ! grep -q 'x\{70\}' $E2T/s"
check "big home: what follows the table" "grep -q '^note: project-slots is 3 but does not apply to proj15' $E2T/s && grep -q '^queued: 1 (queue.md)' $E2T/s && grep -q 'proj05 20251201-0000-old0 merged 2026-01-02 abcdef12' $E2T/s && grep -q '^usage' $E2T/s && grep -q '^usage-mode: .*running: [1-9]' $E2T/s"

printf 'not json' > ~/stub/agents-all.json
$U reg set proj00 Status=working >/dev/null
counted env -u UNIGENT_STATUS_WAIT
check "negative: an answer that is not a list marks no session gone" "test \"\$($U reg get proj00 Status)\" = working && grep -q '^also open on proj00: session b1000002 · ◆ Claude Code · L. · paused' $E2T/s"
done_part
