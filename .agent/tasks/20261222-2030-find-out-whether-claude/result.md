# Task result
Status: done
Summary: The panel now has Projects, Ledger, Queue and Questions; each project with open sessions folds out into its lead, helpers and other sessions, and the Agents and Registry tabs are gone. A project with one session shows one child row, so Enter and arrows behave the same everywhere; one with none opens its detail directly.
Evidence: `claude plugin test .` 77 pass, 0 fail after merging origin/main (includes 44-column expanded and no-session cases); `claude plugin validate .` passes with a warning.
Not checked in a live terminal, including whether `→` and `←` reach the panel; helper rows were tested against stubbed files shaped like the real ones.
Files changed: panel/model.ts, panel/register.tsx, panel/types/index.d.ts, panel/tests/, README.md, this task folder
Branch: feature/live-board-width
Open questions: none
Next step: Run this branch, open /unigent, and try a press, `→`, `←` and an agent row.
Lesson candidate: Claude Code writes each subagent to <session transcript dir>/subagents/agent-*.meta.json (agentType, description, finished) beside its .jsonl.

## What the data does not cover
- Only open sessions are listed; ended ones are not, and the ledger is not used to reconstruct them.
- A helper's working or idle state is inferred from when its transcript was last written; done comes from its `finished` flag.
- Task sessions of a project that is not in the registry no longer show anywhere, and the session showing the panel is not listed.

## 70-column frames (test data; runs of blank rows and ledger rows 9-22 cut)

```
===== projects collapsed (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│                                                                      │
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│                                                                      │
│     PROJECT               STATE    NOTE                          AGE │
│ ▌ ▲ ▸ docs-site           waiting  Which count should the lin…    2h │
│   ✕   storefront-checko…  failed   The sample payment tests f…    5h │
│   ● ▸ shop-api            running  4 agents · 2 working           4m │
│   ✓ ▸ notes-cli           done     export command · 1 agent      30m │
│   ✓   mobile-app          done     Try it on a phone.            10h │
│   ‖   data-pipeline       paused                                  1d │
│   ■   toy-game            stopped                                    │
│   ·   old-prototype       dormant                                    │
│                                                                      │
│ ── 7 today · 3 queued · cleanup ──────────────────────── 1-8 of 8 ── │
│ [Projects]  Ledger   Queue   Questions                               │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

```
===== projects expanded (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│                                                                      │
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│                                                                      │
│     PROJECT               STATE    NOTE                          AGE │
│   ▲ ▸ docs-site           waiting  Which count should the lin…    2h │
│   ✕   storefront-checko…  failed   The sample payment tests f…    5h │
│ ▌ ● ▾ shop-api            running  4 agents · 2 working           4m │
│   ●   lead                working  Time the sample search que…    4m │
│   ✓    designer           done     Draft two layouts for the…    49m │
│   ●    builder            working  Add the index and its samp…    3m │
│   ·    verifier           idle     Check the sample search ag…   11m │
│   ✓ ▸ notes-cli           done     export command · 1 agent      30m │
│   ✓   mobile-app          done     Try it on a phone.            10h │
│   ‖   data-pipeline       paused                                  1d │
│   ■   toy-game            stopped                                    │
│   ·   old-prototype       dormant                                    │
│                                                                      │
│ ── 7 today · 3 queued · cleanup ────────────────────── 1-12 of 12 ── │
│ [Projects]  Ledger   Queue   Questions                               │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

```
===== ledger (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│                                                                      │
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│                                                                      │
│     WHEN         PROJECT             EVENT          OUTCOME          │
│ ▌ ● 12-22 16:00  shop-api            dispatched     aaaa1111         │
│   ✓ 12-22 15:07  docs-site           finished       done             │
│   ✓ 12-22 14:14  notes-cli           pushed         feature/faster…  │
│   · 12-22 13:21  storefront-checko…  queued         daily cap: 8 of… │
│   ■ 12-22 12:28  shop-api            watchdog-stop  over 30m         │
│   ● 12-22 11:35  docs-site           replied        aaaa1111 (messa… │
│   ✕ 12-22 10:42  notes-cli           finished       failed: the sam… │
│   ‖ 12-22 09:49  storefront-checko…  paused         aaaa1111         │
│ ────────────────────────────────────────────────────── 1-22 of 80 ── │
│  Projects  [Ledger]  Queue   Questions                               │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

```
===== queue (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│                                                                      │
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│                                                                      │
│     WHEN         PROJECT               LV  REASON                    │
│ ▌ · 12-22 09:12  notes-cli             L1  daily cap: 8 of 8 tasks…  │
│   · 12-22 09:40  storefront-checkout…  L3  usage limit: the weekly…  │
│   · 12-21 17:05  mobile-app            L2  one task per project: a…  │
│                                                                      │
│ ──────────────────────────────────────────────────────── 1-3 of 3 ── │
│  Projects   Ledger  [Queue]  Questions                               │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```

```
===== questions (70 cols) · 30 rows (viewport 30) =====
┌──────────────────────────────────────────────────────────────────────┐
│                                                                      │
│ █ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30 │
│ █▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █   v0.3.3  ▲ 2                             │
│                                                                      │
│     PROJECT               QUESTION                               AGE │
│ ▌ ▲ docs-site             Which count should the link check r…    2h │
│   ✕ storefront-checkout…  The sample payment tests fail after…    5h │
│                                                                      │
│ ──────────────────────────────────────────────────────── 1-2 of 2 ── │
│  Projects   Ledger   Queue  [Questions]                              │
│                                                                      │
└──────────────────────────────────────────────────────────────────────┘
```
