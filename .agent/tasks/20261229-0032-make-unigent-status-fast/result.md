# Task result
Status: done
Summary: `unigent status` now does its Python work in one process, taking 0.65 s instead of 4.3 s on a fixture of your home's size, with the same output and state. It is committed on dev and live in this worktree; not pushed, not released.
Evidence: tests/e2e.sh 680 passed, 0 failed (183 s); old code fails the three new Python-start checks.
Evidence: old vs new on one fixture: output and state identical (LANG=C and en_US.UTF-8 for output); typecheck ok.
Files changed: scripts/status.py (new), scripts/status.sh, scripts/hooks/hook.py, tests/e2e/96-status-speed.sh and big-home.sh (new), docs/spec.md, CHANGELOG.md
Branch: dev
Verify: `time unigent status` on your home (expected under 1.5 s; I did not run it there).
Open questions: none
Next step: run `unigent status` once and compare with the 6 s you saw.
Lesson candidate: a speed fixture must match the real home's project, session and task counts, and the check should count process starts, not seconds.
