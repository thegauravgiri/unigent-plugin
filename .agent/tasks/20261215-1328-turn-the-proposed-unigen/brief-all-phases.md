# Follow-up (same session): implement EVERY phase of docs/workflows.md now, in one go
Owner, verbatim: "work on everything, don't wait step by step. Make sure to work on everything" and "not phase one, i mean every phase do it at once, don't do step by step". The owner takes your recommendations on the 5 open decisions: no critic + verifier in one L2; defer the memory card and contract files; trial projects chosen later; the rtk-hook change is the owner's settings, so document it as a pattern.
Do everything on your branch (docs/workflow-plan, or a feature branch from it), each part committed separately, in this order. Don't stop between parts. Ask the owner only if you're truly blocked.
Phase 1, as specified in docs/workflows.md:
1. Task 1, cleanup keeps unmerged work and the L3 cap works. Also fix the session count the owner hit today: the orchestrator's own session (running in the unigent home, not named <project>-<task>-L<n>) is counted as working and blocks dispatches. Exclude it. Waiting sessions are already excluded; keep that. Reproduce first in the stub, then add checks: orchestrator not counted; negative: two working task sessions still queue a third.
2. Task 2, the registry tells the truth, with all checks in its table.
3. Task 3, templates and orchestrator rules, plus docs/patterns-proposed.md with the three patterns (rtk bypass for streaming logs, slow media work, browser tests). Don't write into ~/uhome yourself.
Phase 2, "the helper line", as specified:
- task-brief.md gets `Helper: none | plan | diff | research` and a reason;
- agents/verifier.md gets a plan mode (at most 10 issues, blocking or suggestion, reply format);
- orchestrator.md gets the "Which helper" table and the rule to attach the last handoff.md;
- dispatch passes the last handoff.md path of the project's previous task into the brief context;
- the spec.md edits listed.
The plan's gate ("start only when Phase 1 is merged and T9/T10 pass on the sandbox") is waived by the owner. Instead, add e2e checks with the stub for:
- a brief with Helper: plan dispatching at L2 with the plan-mode rules in the session prompt;
- Helper: none at L1 adding no helper text (negative test);
- the handoff attachment.
Note T9/T10 as still to be confirmed live.
Phase 3, "trial", build the tooling now (the two-week trial itself runs later):
- the critique.md line format in the plan-mode rules;
- `Fixes: <task-id>` support in briefs and the ledger;
- a `unigent trial-report [--since DATE]` command computing the metrics table (critic hits, time to done, owner questions, rework within 7 days, usage trend if available) and applying the keep/drop rule;
- docs on how to run the trial;
- e2e checks for trial-report on a fixture ledger, plus a negative test where an empty ledger reports "not enough data".
For every part: reproduce or specify first, then implement, then add checks. Run the full suite after each part (`env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`) and report the counts. Update docs/workflows.md to say what's implemented. CHANGELOG under "Unreleased". No version bump, no tag, no release, no push.
Helpers: use them only where they pay off, e.g. one verifier at the end reviewing the full diff against the spec tables. Keep to the L3 caps.
Out of bounds: ~/uhome and the installed plugin cache; releasing; pushing.
Needs owner approval for: push, release
Final message: use the task result format; list each part's checks with pass/fail, the suite totals, and what's left to confirm live (T9/T10, the idle_prompt behaviour).
