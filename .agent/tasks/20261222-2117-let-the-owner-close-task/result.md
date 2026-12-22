# Task result
Status: done
Summary: The live panel now names each task session by its task, dims finished ones, and can close one session (`x`) or all finished ones (`f`), asking y/n for every session. Closing only stops the session through the new `unigent close`; nothing is deleted.
Evidence: tests/e2e.sh 430 passed, 0 failed (416 before + 14 new); claude plugin test . 84 pass, 0 fail; claude plugin validate passes with warnings.
Files changed: scripts/close.sh, bin/unigent, panel/model.ts, panel/register.tsx, panel/types/index.d.ts, panel/tests/, tests/e2e.sh, README.md, docs/spec.md
Branch: feature/close-task-sessions
Open questions: Your note mentioned "delete": closing deletes nothing. Do you also want a separate, confirmed step that deletes a closed session's worktree and branch? (Today `unigent cleanup` does that, only for merged and clean work.)
Next step: Review the branch, push it and open a PR into main; origin/main was fetched and had nothing new to merge.
Lesson candidate: `claude agents` often reports a finished background session as `blocked`, so judge "finished" by the task's result.md and the registry, not the state alone.

Frames from the panel tests (invented data, title rows left out).

```
┌──────────────────────────────────────────────────────────────────────┐
│     PROJECT                   STATE    NOTE                      AGE │
│   ▲   docs-site               waiting  Which count should the…    2h │
│   ✕   storefront-checkout-s…  failed   The sample payment tes…    5h │
│ ▌ ● ▾ shop-api                running  3 agents · 1 working       4m │
│     ├─ ● width tree           working  Time the sample search…    4m │
│     ├─ ✓ release 0.3.4        done     Bash · Time the sample…   20m │
│     └─ ✓ owner sort rows      done     Bash · Time the sample…   20m │
│   ✓   notes-cli               done     Review the branch and…    30m │
│   ✓   mobile-app              done     Try it on a phone.        10h │
│   ‖   data-pipeline           paused                              1d │
│   ■   toy-game                stopped                                │
│   ·   old-prototype           dormant                                │
│ ── 7 today · 3 queued · cleanup ────────────────────── 1-11 of 11 ── │
│ [Projects]  Ledger   Queue   Questions                               │
└──────────────────────────────────────────────────────────────────────┘
```

```
┌──────────────────────────────────────────────────────────────────────┐
│ ← shop-api                                    ✓ release 0.3.4 · done │
│ GOAL                                                                 │
│   Make the sample search faster                                      │
│ LAST SAID                                                            │
│   Bash · Time the sample search query again with the new index       │
│ RESULT                                                               │
│   Released 0.3.4.                                                    │
│ TASK         20260101-0800-release-the-plugin-as-0                   │
│ STARTED      21:23 · 4m ago                                          │
│   Close release 0.3.4?                                               │
│   y: yes, close   n: no, keep                                        │
│ ── esc back ──────────────────────────────────────────────────────── │
│ [Projects]  Ledger   Queue   Questions                               │
└──────────────────────────────────────────────────────────────────────┘
```
