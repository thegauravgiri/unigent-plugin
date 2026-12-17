# Task result
Status: done
Summary: Added `unigent pr <project> [branch] [--dry-run] [--title] [--body-file]`: pushes the task branch and opens a PR into the registry Base via gh, az repos or glab (picked from the remote URL), or pushes and prints the web link when the CLI is missing or the host unknown.
Evidence: e2e suite in a throwaway HOME: 233 passed, 0 failed (15 of them new, for pr: each host, missing CLI, unknown host, existing PR, conflict files, dry-run, shared-branch and remote-ahead refusals, title/body flags, and a negative test where the previous release has no `pr` command and a Base of dev is targeted instead of main). bash -n and py_compile pass. I merged origin/main into the task branch before writing this (already up to date); the suite was rerun after.
Files changed: scripts/pr.sh, scripts/pr.py, scripts/lib.sh (task_branch helper, shared with push.sh), scripts/push.sh, scripts/dispatch.sh (task sessions merge origin/<base> before the result), bin/unigent, commands/pr.md, templates/orchestrator.md, README.md, docs/spec.md, CHANGELOG.md, tests/e2e.sh
Branch: feature/unigent-pr-command
Open questions: Not run against a real gh/az/glab (stubs only, as required); the JSON flags used (`gh pr list --json number,url,mergeable`, `az repos pr list --status active`, `glab mr list -F json`) follow each CLI's documented options.
Next step: owner review; push and a real PR only on request.
Lesson candidate: `git remote get-url` expands insteadOf rules, so fake-host tests need `remote.<name>.pushurl` plus an ssh-style URL with GIT_SSH_COMMAND=false.
