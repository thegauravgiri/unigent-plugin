# Handoff
Goal: Add `unigent pr` to push a task branch and open a pull request into the project's Base on any git host.
Done: pr.sh/pr.py (host adapters gh, az, glab; web-link fallback; existing-PR detection; merge status and conflicting files; title/body from result.md and handoff.md, secrets masked; --title/--body-file/--dry-run); shared task_branch helper in lib.sh; /unigent:pr command; orchestrator rules; task sessions merge origin/<base> before the result; README, spec, CHANGELOG (Unreleased); 15 e2e checks with stub CLIs.
Next: owner review; real-CLI smoke test on a scratch repo.
Files touched: see result.md
How to verify: env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh (233 passed). Negative test: "negative: the release before this feature has no pr command", plus the contrast check that an unset Base targets main while Base=dev targets dev.
Decisions: dry-run never calls the host CLI (so it reports no existing PR); an already-pushed branch is not pushed again; merge status polled up to 5 times (UNIGENT_PR_POLLS, UNIGENT_PR_WAIT); conflict files found by a throwaway merge in a temp worktree, which works on any git version; no version bump (not a release).
Open questions: none blocking.
