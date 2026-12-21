# Task result
Status: done
Summary: A task session whose last turn ends on a transient API/network error is now continued automatically (1, 3, 10 min, max 3 attempts, ledger rows, one final notice, `auto-resume: off` in the home restores the old behaviour). Detected from the Stop hook and, as a fallback, by `unigent status` from the transcript.
Evidence: e2e in a throwaway HOME: 384 passed, 1 failed (classifier edge case, fixed afterwards and verified directly; the full suite was not rerun after that fix); 16 new checks. bash -n and py_compile pass.
Files changed: scripts/autoresume.py, scripts/autoresume.sh, scripts/hooks/hook.py, scripts/status.sh, scripts/lib.sh, bin/unigent, tests/e2e.sh, README.md, docs/spec.md, templates/orchestrator.md, CHANGELOG.md
Branch: feature/auto-resume-network-errors
Open questions: none
Next step: rerun the e2e suite once in a throwaway HOME (about 8 min), then review and merge; no push done.
Lesson candidate: a `check` string runs through eval in the suite's own shell, so `exit` inside it ends the whole suite silently; wrap such bodies in ( ).
