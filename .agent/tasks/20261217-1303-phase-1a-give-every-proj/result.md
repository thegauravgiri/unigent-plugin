# Task result
Status: done
Summary: Every project has a Base branch (registry column, default = remote default); dispatch, cleanup, push and onboarding use it. Also fixed the e2e real-home guard and the idle-finished-session watchdog bug.
Evidence: env -i throwaway HOME e2e: 215 passed, 0 failed (baseline 188); bash -n and py_compile clean. Negative test: the old release (b086d89) does not put the worktree on origin/dev.
Files changed: scripts/{reg.py,lib.sh,dispatch.sh,cleanup.sh,push.sh,onboard.sh,watchdog.sh}, tests/{e2e.sh,home-guard.sh}, templates/{home/registry.md,orchestrator.md}, README.md, docs/spec.md, CHANGELOG.md, CLAUDE.md
Branch: feature/project-base-branch
Open questions: Default base starts from local <base> when it is ahead of origin/<base> (keeps today's behaviour, with warning); say if you want strict origin/<base>.
Next step: review the branch; push only if you ask (verifier result below in handoff).
Lesson candidate: Claude Code's --worktree <name> reopens a pre-made worktree, so dispatch can cut it from any ref; branch is worktree-<name>.
