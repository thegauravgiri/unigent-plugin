# Task result
Status: done
Summary: `unigent reply` now takes `--context`/`--context-file` and sends the owner's words verbatim plus a separate "Context checked by the orchestrator" part on both the live and resume paths. The context is recorded in the task folder's `replies.md`; rules, spec, README, CHANGELOG and the task prompt are updated.
Evidence: e2e (throwaway HOME): 319 passed, 0 failed (311 before, 8 new reply checks); bash -n and py_compile pass.
Files changed: scripts/reply.sh, scripts/dispatch.sh, templates/orchestrator.md, docs/spec.md, README.md, CHANGELOG.md, commands/reply.md, tests/e2e.sh
Branch: feature/reply-verified-context
Open questions: none
Next step: review the branch; push only if you ask.
Lesson candidate: when an orchestrator relays an answer, pass verified facts separately from the owner's words so sessions do not act on stale findings.
