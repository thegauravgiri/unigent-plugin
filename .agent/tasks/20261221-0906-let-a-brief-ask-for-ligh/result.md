# Task result
Status: done
Summary: A brief line `Checks: light | full` (default full) now makes the session run a build or syntax check plus one targeted check instead of the full suites, and `unigent reply --checks light` carries the same request. Defaults are unchanged: the prompt has no light text without the line.
Evidence: e2e in a throwaway HOME: 330 passed, 0 failed (before: 319; 11 new check lines, incl. the negative default-prompt test). bash -n and py_compile pass. Merged origin/main (fetched; no changes or conflicts) and reran the suite after.
Files changed: scripts/dispatch.sh, scripts/reply.sh, templates/task-brief.md, templates/orchestrator.md, commands/reply.md, tests/e2e.sh, README.md, docs/spec.md, CHANGELOG.md
Branch: feature/light-checks
Open questions: none
Next step: review and merge feature/light-checks into main; no push done.
Lesson candidate: Tests that run a real dispatch must restore ledger and registry afterwards, or later daily-cap checks fail.
