# Plan
Work in a scratch clone ($CLAUDE_JOB_DIR/tmp/clone), bring finished commits here with a fast-forward only.
1. livechg: start.txt at dispatch; skip untouched branches (tip == start, or reflog = creation/rename/ff from base); undo old wrong records.
2. watchdog: 3 good listings before giving up. 6. task ID argument.
3. dispatch: lock around cap check + pid-stamped slot reservation until the registry write.
4. cleanup: blocked without process = finished, never with an unanswered question. 5. git cherry (no + lines, no merge commits).
7. status pid file checked and removed. 8. missing setup command said once.
Speed: status does not wait; cleanup one listing + one for-each-ref; py.sh cache; e2e split into parallel parts.
Then checks, spec, CHANGELOG, verifier (diff).
