# Task result
Status: done
Summary: `dispatch --attach <file>` copies files into context/ and lists them; finished idle sessions are reused (stopped, transcript kept) behind a default-on setting, `Fixes:` resumes in place; orchestrator rules added.
Evidence: tests/e2e.sh in a throwaway HOME: 258 passed, 0 failed (233 before this task); bash -n and py_compile pass.
Files changed: scripts/dispatch.sh, scripts/lib.sh, templates/orchestrator.md, templates/home/gitignore, tests/e2e.sh, README.md, docs/spec.md, CHANGELOG.md, .agent/tasks/20261217-1334-phase-1c-and-2c-attach-f/*
Branch: feature/attach-files-and-session-reuse
Open questions: the previous code did not queue a done+idle session as "project busy" (it never counted it as running); the negative test shows it never stops it. Real-CLI smoke test of reuse still to do.
Next step: owner review; push is due when approved (not pushed).
Lesson candidate: in this suite a stubbed session counts toward caps only if the registry Status is not idle, so reuse/busy tests must set the registry status to match.
