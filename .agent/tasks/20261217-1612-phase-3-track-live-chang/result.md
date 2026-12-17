# Task result
Status: done
Summary: Added live-change tracking after merge (`unigent confirm`, build status per host), an after-merge hook point, `unigent lessons` and `unigent report`, and the short-report rules.
Evidence: e2e suite 350 passed, 0 failed (was 302); bash -n and py_compile clean.
Files changed: scripts/livechg.py, lessons.py, report.py (new); status.sh, cleanup.sh, pr.sh, dispatch.sh, bin/unigent; templates (brief, result, handoff, orchestrator); README, docs/spec.md, CHANGELOG; tests/e2e.sh
Branch: feature/track-live-changes-lessons-report
Open questions: none
Next step: owner review; no push done.
Live change: no
Lesson candidate: Detect merges before cleanup deletes the branch, and write a marker file so hooks run once.
