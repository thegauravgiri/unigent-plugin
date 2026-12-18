# Plan
1. In scripts/lib.sh (reuse_enabled, reuse_idle_minutes) and scripts/dispatch.sh:154 put 2>/dev/null before the < redirect.
2. Add e2e check: dispatch with no setting files has no "No such file" on stderr.
3. Verify negative on old code, run suite and bash -n, merge origin/main, commit.
