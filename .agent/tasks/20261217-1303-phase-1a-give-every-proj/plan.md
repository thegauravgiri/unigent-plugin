# Plan
1. reg.py: Base column (appended; old registries pad "-"); `reg set p Base dev` pair form; seed registry template.
2. lib.sh: base_branch / base_ref / detect_base helpers.
3. dispatch.sh: create worktree from origin/<base> (fetch; local fallback), pass --worktree <task-id>, write worktree.txt, prompt base check uses start ref.
4. cleanup.sh: merged = in origin/<base> (local base with no remote); reasons in dry-run; -D after own check.
5. push.sh: compare to origin/<base>, print Base line. onboard.sh: detect + propose, --base option.
6. watchdog.sh: finished result + idle -> mark idle, ledger finished, exit; task_sessions ignores sessions the registry says are idle.
7. tests/home-guard.sh + e2e checks (default, non-default base, upgrade, no remote, guard, negative test).
8. Docs: README, spec, orchestrator template, CHANGELOG (Unreleased).
Decision: default base keeps today's behaviour: if local <base> contains origin/<base> (ahead), start from local and warn.
