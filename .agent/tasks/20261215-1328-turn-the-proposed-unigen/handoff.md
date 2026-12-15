# Handoff
Goal: Build every phase of docs/workflows.md.
Done: Phase 1 (cleanup, caps, registry, templates, patterns), Phase 2 (helper line, plan mode, last handoff), Phase 3 tooling (ledger tags, critique counts, usage log, trial-report, guide).
Next: the owner reviews and merges. Then the live checks on the sandbox, a release when the owner asks, and the trial on two projects.
Files touched: see result.md.
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh` ends with "131 passed, 0 failed" (takes about a minute). Negative test: in a copy of the repository, `git checkout 1a2b4ea -- scripts` and run it again; the checks for the fixed bugs fail.
Deploy (live changes only): none. Nothing is released; `version` is unchanged.
Decisions:
- Control tasks carry `Trial: control`, because the ledger could not tell them apart.
- Rework counts from the task's finish, because the ledger does not know the merge date.
- A helper below L2 and an unreadable Helper line are refused, so a critic never goes missing silently.
- `dev-mode` uses the new count too; the orchestrator's own session used to block it.
- When in doubt a session counts as asking, and cleanup keeps it.
Open questions: T9, T10, background_tasks and idle_prompt with the real CLI. Windows was not tested.

Placeholders only: never credentials, tokens or client data (use YOUR_API_KEY).
