# Task result
Status: done
Summary: Task sessions now rename their worktree branch to feature/fix/chore/docs/<slug> and record it in branch.txt; cleanup identifies branches by those records (legacy worktree-* still handled).
Evidence: `env -i HOME=$(mktemp -d) PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` -> "== 61 passed, 0 failed" (51 old + 10 new: prompt rename, (a) recorded and shown, push default, guard feature/ allowed and feature/x:main denied, (b) merged recorded feature/ branch and legacy branch removed, (c) unrecorded merged, unrecorded unmerged and recorded unmerged kept). bash -n and py_compile pass.
Files changed: scripts/dispatch.sh, scripts/cleanup.sh, scripts/push.sh, scripts/hooks/hook.py, tests/e2e.sh, README.md, docs/spec.md, templates/orchestrator.md, CHANGELOG.md, .claude-plugin/plugin.json (0.2.4, no tag), .agent/tasks/...
Branch: feature/task-branch-names
Open questions: Project CLAUDE.md is untracked in this worktree base, so its v0.2.3 mention was not updated. Sessions that rename but never record, and whose Stop hook never ran, are left uncleaned (safe side).
Next step: review and merge feature/task-branch-names; push only if you ask.
Lesson candidate: In a double-quoted bash prompt string, backticks run as command substitution; escape them.
