# Task result
Status: done
Summary: The live panel is rebuilt: a rainbow title and six aligned lists with a highlighted row, Enter/Esc details, and a tab row that stays at the bottom. Not yet seen in the live terminal: tests cannot check real key presses, focus or colours.
Evidence: `claude plugin test .`: 66 pass, 0 fail (27 before), including 80 ledger rows at 44 columns.
`tests/e2e.sh` in a throwaway home: 416 passed, 0 failed. `tsc` is not installed here, so types were not checked.
Two verifier rounds; all function bugs found are fixed and tested, but the last three fixes had no independent review. origin/main fetched: nothing to merge.
Files changed: panel/register.tsx, panel/model.ts (new), panel/types/index.d.ts, panel/tests/ (draw.ts and keys.test.tsx new), README.md (Live board), the task folder
Branch: feature/live-board-lists
Open questions: May this project keep the panel's own terminal look, or do you want the Proshore design system plugin? It was kept: the Proshore plugin on this machine holds only a manifest.
Next step: open the panel from this branch, hold `j` past the bottom of the Ledger after clicking a row (one highlight only), then merge into main if it looks right.
Lesson candidate: In the Claude Code terminal a plain Button with a hotkey draws "k: " in front of its label, so count those 3 cells and make the test renderer draw them.

## Final frames, 70 columns (blank rows left out; invented data)
```
===== projects (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     PROJECT               STATE    NOTE                          AGE │
│ ▌ ▲ docs-site             waiting  Which count should the lin…    2h │
│   ✕ storefront-checkout…  failed   The sample payment tests f…    5h │
│   ● shop-api              running  Time the sample search que…    4m │
│   ✓ notes-cli             done     Review the branch and push…   30m │
│   ✓ mobile-app            done     Try it on a phone.            10h │
│   ‖ data-pipeline         paused                                  1d │
│   ■ toy-game              stopped                                    │
│   · old-prototype         dormant                                    │
│ ── 7 today · 3 queued · cleanup ──────────────────────── 1-8 of 8 ── │
│ [Projects]  Agents   Registry   Ledger   Queue   Questions           │
└──────────────────────────────────────────────────────────────────────┘
===== agents (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     PROJECT             STATE    LV  DOING                       AGE │
│ ▌ ● shop-api            running  L1  Time the sample search q…    4m │
│   ▲ docs-site           waiting  L2  Asked how redirects shou…    2h │
│   ✓ notes-cli           done     L1  Added an export command.    30m │
│ ──────────────────────────────────────────────────────── 1-3 of 3 ── │
│  Projects  [Agents]  Registry   Ledger   Queue   Questions           │
└──────────────────────────────────────────────────────────────────────┘
===== registry (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     PROJECT               STATUS       LV  LAST TASK                 │
│ ▌ ▲ docs-site             needs-input  L2  link check                │
│   ✕ storefront-checkout…  failed       L3  split the payment step o… │
│   ● shop-api              working      L1  search speed              │
│   · notes-cli             idle         L1  export command            │
│   · mobile-app            idle         L1  dark theme                │
│   ‖ data-pipeline         paused       L2  nightly import of the sa… │
│   ■ toy-game              stopped      L0  sound effects             │
│   · old-prototype         dormant                                    │
│ ──────────────────────────────────────────────────────── 1-8 of 8 ── │
│  Projects   Agents  [Registry]  Ledger   Queue   Questions           │
└──────────────────────────────────────────────────────────────────────┘
===== ledger (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     WHEN         PROJECT             EVENT          OUTCOME          │
│ ▌ ● 12-22 16:00  shop-api            dispatched     aaaa1111         │
│   ✓ 12-22 15:07  docs-site           finished       done             │
│   ✓ 12-22 14:14  notes-cli           pushed         feature/faster…  │
│   · 12-22 13:21  storefront-checko…  queued         daily cap: 8 of… │
│   ■ 12-22 12:28  shop-api            watchdog-stop  over 30m         │
│   ● 12-22 11:35  docs-site           replied        aaaa1111 (messa… │
│   ✕ 12-22 10:42  notes-cli           finished       failed: the sam… │
│   ‖ 12-22 09:49  storefront-checko…  paused         aaaa1111         │
│   ● 12-22 08:56  shop-api            dispatched     aaaa1111         │
│   ✓ 12-22 07:03  docs-site           finished       done             │
│   ✓ 12-22 06:10  notes-cli           pushed         feature/faster…  │
│   · 12-22 05:17  storefront-checko…  queued         daily cap: 8 of… │
│   ■ 12-21 16:24  shop-api            watchdog-stop  over 30m         │
│   ● 12-21 15:31  docs-site           replied        aaaa1111 (messa… │
│   ✕ 12-21 14:38  notes-cli           finished       failed: the sam… │
│   ‖ 12-21 13:45  storefront-checko…  paused         aaaa1111         │
│   ● 12-21 12:52  shop-api            dispatched     aaaa1111         │
│   ✓ 12-21 11:59  docs-site           finished       done             │
│   ✓ 12-21 10:06  notes-cli           pushed         feature/faster…  │
│   · 12-21 09:13  storefront-checko…  queued         daily cap: 8 of… │
│   ■ 12-21 08:20  shop-api            watchdog-stop  over 30m         │
│   ● 12-21 07:27  docs-site           replied        aaaa1111 (messa… │
│ ────────────────────────────────────────────────────── 1-22 of 80 ── │
│  Projects   Agents   Registry  [Ledger]  Queue   Questions           │
└──────────────────────────────────────────────────────────────────────┘
===== queue (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     WHEN         PROJECT               LV  REASON                    │
│ ▌ · 12-22 09:12  notes-cli             L1  daily cap: 8 of 8 tasks…  │
│   · 12-22 09:40  storefront-checkout…  L3  usage limit: the weekly…  │
│   · 12-21 17:05  mobile-app            L2  one task per project: a…  │
│ ──────────────────────────────────────────────────────── 1-3 of 3 ── │
│  Projects   Agents   Registry   Ledger  [Queue]  Questions           │
└──────────────────────────────────────────────────────────────────────┘
===== questions (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│     PROJECT               QUESTION                               AGE │
│ ▌ ▲ docs-site             Which count should the link check r…    2h │
│   ✕ storefront-checkout…  The sample payment tests fail after…    5h │
│ ──────────────────────────────────────────────────────── 1-2 of 2 ── │
│  Projects   Agents   Registry   Ledger   Queue  [Questions]          │
└──────────────────────────────────────────────────────────────────────┘
===== empty queue (70 cols) · 20 rows (viewport 20) =====
┌──────────────────────────────────────────────────────────────────────┐
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3                                  │
│   Nothing is queued.                                                 │
│ ──────────────────────────────────────────────────────────────────── │
│  Projects   Agents   Registry   Ledger  [Queue]  Questions           │
└──────────────────────────────────────────────────────────────────────┘
```
