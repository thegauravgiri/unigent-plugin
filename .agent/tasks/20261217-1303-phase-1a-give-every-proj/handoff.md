# Handoff
Goal: Give every project a base branch used by dispatch, cleanup, push and onboarding, and fix the e2e home guard and the idle-finished watchdog bugs.
Done: Base column + reg pair form; base_branch/base_ref/detect_base helpers; dispatch creates worktree from origin/<base> and passes --worktree <task-id>, writes worktree.txt; cleanup merged = in origin/<base> (local base with no remote), reasons per item; push prints base; onboarding proposes/asks once (--base to set); watchdog marks finished idle sessions; idle-registered sessions hold no slot; tests/home-guard.sh; docs and CHANGELOG (Unreleased).
Next: owner review; push on request. Not verified against a real `claude` CLI: that `--bg --worktree <existing name>` reopens the pre-made worktree (per the docs; the suite uses a stub).
Files touched: see result.md
How to verify: env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh (about 2.5 min); negative test is the check "negative: the old code does not start the worktree on origin/dev".
Decisions: default base keeps today's behaviour (local base ahead of origin is used, with warning); -D after own merge check in cleanup because -d judges against HEAD; registry-idle sessions excluded from slots; no version bump (not a release).
Open questions: none blocking.
