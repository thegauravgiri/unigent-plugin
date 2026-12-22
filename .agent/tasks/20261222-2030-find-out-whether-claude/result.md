# Task result
Status: done
Summary: An open project's agents now hang under it as a tree (`├─`, `└─` for the last, dimmed), with the STATE, NOTE and AGE columns still under the project's. Helpers and other sessions sit at the same tree level as the lead, and at 44 columns the tree starts two columns further left to leave room for role names.
Evidence: `claude plugin test .` 77 pass, 0 fail after merging origin/main, with new checks for connectors and column alignment and the 44-column no-wrap case; not checked in a live terminal.
Files changed: panel/model.ts, panel/register.tsx, panel/tests/render.test.tsx, this task folder
Branch: feature/live-board-width
Open questions: none
Next step: Run this branch, open /unigent and expand a project.
Lesson candidate: none

## 70-column expanded frame (test data, blank rows cut)
```
===== projects expanded (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     PROJECT               STATE    NOTE                          AGE │
│   ▲ ▸ docs-site           waiting  Which count should the lin…    2h │
│   ✕   storefront-checko…  failed   The sample payment tests f…    5h │
│ ▌ ● ▾ shop-api            running  4 agents · 2 working           4m │
│     ├─ ● lead             working  Time the sample search que…    4m │
│     ├─ ✓ designer         done     Draft two layouts for the…    49m │
│     ├─ ● builder          working  Add the index and its samp…    3m │
│     └─ · verifier         idle     Check the sample search ag…   11m │
│   ✓ ▸ notes-cli           done     export command · 1 agent      30m │
│   ✓   mobile-app          done     Try it on a phone.            10h │
│   ‖   data-pipeline       paused                                  1d │
│   ■   toy-game            stopped                                    │
│   ·   old-prototype       dormant                                    │
│ ── 7 today · 3 queued · cleanup ────────────────────── 1-12 of 12 ── │
│ [Projects]  Ledger   Queue   Questions                               │
└──────────────────────────────────────────────────────────────────────┘
```
