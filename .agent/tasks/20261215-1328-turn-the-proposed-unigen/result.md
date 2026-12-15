# Task result
Status: done
Summary: The final plan is in docs/workflows.md, reviewed in two critique rounds and checked against sources.
Final workflow:
1. The orchestrator picks project and level, writes the brief, and attaches the last handoff.md.
2. One fresh lead session per task does the work. No permanent PM and no chat between PMs.
3. L0 and L1 stay solo. L2 adds one helper, named in the brief: plan critic, diff verifier or researcher.
4. The lead writes plan.md. The critic returns at most 10 issues; a second round runs only after blocking issues.
5. If they still disagree, or the plan is high-risk, the owner decides.
6. The lead builds, then checks "Done when" and the negative test.
7. Parallel builders, or a critic plus a verifier, need L3 and the owner's approval.
8. For live changes the handoff holds the deploy command, smoke test, rollback and limits.
9. The owner reviews, merges, pushes and deploys.
Top 3 changes from review and research:
1. Two new roles and two flags became one Helper line that reuses the verifier; the draft broke the spec's caps.
2. The memory card and contract files are deferred; the existing handoff.md is attached instead.
3. Phase 1 became three tasks with files, checks and negative tests, and the trial got a comparison group and a keep rule.
Evidence: Critique round 1: 5 blocking, all resolved. Round 2: 3 blocking, all accepted; those last edits were not reviewed again (two-round limit). Seven failure cases were tried with a stub claude in a throwaway HOME: six are bugs, one is correct behaviour. The false needs-input was also seen live in this session. No code changed, so the test suite was not run. The Phase 1 fixes are designs, not prototypes.
Files changed: docs/workflows.md, docs/workflows-draft.md, .agent/tasks/20261215-1328-turn-the-proposed-unigen/
Branch: docs/workflow-plan
Open questions: the five under "Open decisions for the owner" in docs/workflows.md. The first is whether to start Phase 1.
Next step: Review and merge docs/workflow-plan, then approve Phase 1 task 1 (cleanup can remove unmerged worktrees).
Lesson candidate: A lead that ends its turn while a helper runs is marked needs-input within seconds; check `claude agents` before treating that as a question or restarting the session.
