# Task result
Status: done
Summary: `unigent approve <project|task> ["note"]` now writes an HMAC-signed record that sessions check with `--verify`; with `approval: signed` in the home they refuse relayed text as approval, and the default (off) is unchanged.
Evidence: e2e in a throwaway HOME: 414 passed, 0 failed (401 before, 13 new checks incl. default-off negative test); bash -n and py_compile pass. origin/main merged (already up to date).
Files changed: scripts/approve.py (new), bin/unigent, scripts/dispatch.sh, scripts/lib.sh, scripts/hooks/guard.py, guard.sh, hooks/hooks.json, templates/orchestrator.md, README.md, docs/spec.md, CHANGELOG.md, tests/e2e.sh
Branch: feature/owner-signed-approval
Open questions: none
Next step: review the branch; no push done (stacked on feature/setup-finds-user-local-tools, merged by fast-forward).
Lesson candidate: Bash reads a running script incrementally; do not edit tests/e2e.sh while a background run of it is in progress.
