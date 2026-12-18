# Task result
Status: done
Summary: Put `2>/dev/null` before the `<` redirect in `reuse_enabled`, `reuse_idle_minutes` and the same pattern in dispatch.sh (usage-mode), so absent setting files no longer print errors. Defaults are unchanged (reuse on, 5 minutes).
Evidence: Full e2e in a throwaway HOME: 311 PASS, 0 FAIL; `bash -n` passes. The new check fails on the old scripts and passes on the fix. origin/main was fetched and merged ("Already up to date").
Files changed: scripts/lib.sh, scripts/dispatch.sh, tests/e2e.sh, .agent/tasks/20261218-1117-stop-dispatch-printing-s/*
Branch: fix/dispatch-missing-setting-stderr
Open questions: none
Next step: Review the branch; nothing pushed.
Lesson candidate: In bash, `cmd < missing 2>/dev/null` reports the open error because redirects run left to right; write `2>/dev/null < file`.
