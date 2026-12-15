# Task result
Status: done
Summary: All three phases of docs/workflows.md are built on docs/workflow-plan. Suite: 131 passed, 0 failed. The two-week trial has not started; its tooling is ready.
Evidence: suite after each part: baseline 61, part 1 73, part 2 84, part 3 89, phase 2 101, phase 3 121, verifier fixes 131, always 0 failed. Each bug's check failed before its fix. One independent verifier passed the full diff; its findings are in verify.md.
Checks, all pass:
- Phase 1 task 1 (12): orchestrator not counted; waiting sessions not counted; two working still queue a third; second L3 queued; L3 allowed beside L1; cleanup keeps pushed unmerged (done, stopped); keeps unknown worktree; keeps untracked files; keeps waiting session; dry-run removes nothing; removes merged
- Phase 1 task 2 (14): helper wait stays working; question beside a server, after a completed helper and after a failed helper still asks; result beside a helper still lands; plain question still asks; idle notice keeps idle; permission prompt, untyped notification and question dialog still ask; unlisted session stopped, or idle with a result; agents failure and agents garbage change nothing
- Phase 1 task 3 (5): brief lines; handoff deploy steps; idle-notice rule synced; proposed patterns; old-style brief still dispatches
- Phase 2 (18): plan, diff and research rules sent; plan refused at L1; none and the unedited line add nothing; unknown and unreadable helper refused; four markdown forms; CRLF; high-risk plans go to the owner; last handoff attached; no handoff, no mention; verifier plan mode; orchestrator table
- Phase 3 (21): ledger tags (helper and fixes, control, none); bad Fixes refused; critique counts, first line only; usage at dispatch and finish; report keeps, drops, leaves to the owner (too slow, under 6), filters by date, counts rework and questions, usage trend present and absent; "not enough data" for an empty ledger and for no trial tasks; bad date refused; guide exists
To confirm live: T9 and T10 on the sandbox; that the real Stop hook lists the running helper in background_tasks; whether idle_prompt fires in background sessions.
Files changed: scripts/ (cleanup, dispatch, status, lib, dev-mode, usage, trial_report, hooks/hook), bin/unigent, agents/verifier.md, templates/, tests/e2e.sh, docs/ (workflows, spec, trial, patterns-proposed), README.md, CLAUDE.md, CHANGELOG.md
Branch: docs/workflow-plan
Open questions: none that block. The owner still picks the trial projects.
Next step: review and merge docs/workflow-plan. The installed plugin keeps the old behaviour until a release or dev-mode.
Lesson candidate: Write the check first and watch it fail; here that caught a test blocked by the daily cap and a cleanup change that would have kept merged worktrees.
