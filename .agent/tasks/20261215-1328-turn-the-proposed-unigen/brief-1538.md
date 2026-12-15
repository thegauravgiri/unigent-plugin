# Follow-up (same session): implement all of Phase 1 now
Owner, verbatim: "work on everything, don't wait step by step. Make sure to work on everything". The owner takes your recommendations on the 5 open decisions: start Phase 1 (all three tasks); no critic + verifier in one L2; defer the memory card and contract files; pick the trial projects later; the rtk-hook change is the owner's settings, so just document it as a pattern.
Do, on your branch docs/workflow-plan (or a feature branch from it), in this order, with each task committed separately:
1. Task 1, "Cleanup keeps unmerged work, and the L3 cap works", exactly as in docs/workflows.md. Also fix the session count the owner hit today: the orchestrator's own session (running in the unigent home, not named <project>-<task>-L<n>) and sessions in a waiting state (blocked / needs-input) must not count toward the working-session cap. Reproduce first in the stub: a live orchestrator plus one blocked task session queued an L1 dispatch. Then fix it. Checks: orchestrator not counted; blocked not counted; negative: two working task sessions still queue a third.
2. Task 2, "The registry tells the truth about a session", exactly as specified, with all checks in its table.
3. Task 3, "Templates and orchestrator rules", exactly as specified. Also add the three patterns (streaming logs with rtk bypass, slow media work, browser tests) as a doc the owner can promote, e.g. docs/patterns-proposed.md. Don't write into ~/uhome/knowledge yourself.
For each task: reproduce the bug first in the stub, then fix, then add its checks. Run the full suite after each task: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`. Report counts per task. Add a CHANGELOG entry under "Unreleased". No version bump, tag or release.
Use helpers only where they pay off (e.g. one verifier at the end, reviewing the full diff against the spec tables). Keep to the L3 caps.
Out of bounds: ~/uhome and the installed plugin cache; releasing; pushing.
Needs owner approval for: push, release
Final message: use the task result format; list each task's checks with pass/fail and the suite totals.
