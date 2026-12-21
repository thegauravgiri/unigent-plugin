# Task result
Status: done
Summary: Finished (done or failed) idle sessions are now reused at once, with the child processes that will stop printed, and `l3-slots` lets two L3 tasks run on different projects. Defaults for reuse changed as the brief asked; a set `reuse-idle-minutes` keeps the old wait.
Evidence: e2e in a throwaway HOME after merging feature/auto-resume-network-errors and origin/main: see handoff (329 pass before the merge, 10 new checks); bash -n and py_compile pass.
Files changed: scripts/lib.sh, scripts/dispatch.sh, tests/e2e.sh, README.md, docs/spec.md, templates/orchestrator.md, CHANGELOG.md
Branch: feature/reuse-finished-sessions-l3-slots
Open questions: none
Next step: review the branch; push only when you ask.
Lesson candidate: A test that depended on a default (5 idle minutes) needs the setting made explicit when the default changes; keep it as the negative test.
