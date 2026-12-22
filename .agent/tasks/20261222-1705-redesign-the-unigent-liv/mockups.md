# Live panel: three layouts

Recommendation: **Layout A (quiet table)**. All names and data below are invented. Widths are inner widths: 68 at 70 columns, 42 at 44 columns. The colour and icon vocabulary is the panel's own `LOOK`, extended. No new components: `Box`, `Text`, `Button`, `Input`, `Markdown`.

## Shared by all three

### Frame

```
(blank)                 |
title row 1             |  title block, 4 rows
title row 2             |
(blank)                 |
header row                 1 row (not in C)
list window                N rows, padded with blank lines up to N
footer rule                1 row: tab-specific text left, position right
tab row                    1 row, the pane's last row
```

`N = bodyRows - 4 (title) - 1 (header) - 2 (rule, tabs) - rows used by an open banner`, at least 1. Pad with real blank lines (do not rely on flex), so two rows of data still leave the tab row on the pane's bottom edge. If `bodyRows` is missing, use 24.

### Title

Full (inner 42 and up). Gradient per column, left to right: red, orange, yellow, green, cyan, blue. The hex gradient in the paused worktree is the one exception to named colours.

```
█ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30
█▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █  v0.3.3  ▲ 1
```

Compact (inner below 42, one row): `UNIGENT v0.3.3  ▲ 1` with the clock at the right. The clock stays the refresh button. `▲ 1` is the waiting count, yellow, hidden at zero.

### Drawing rules

| Thing | How it is drawn | Without colour |
| --- | --- | --- |
| Selected row | `▌` cyan in column 0, `backgroundColor="gray"` across the whole padded width, name bold, nothing dim | `▌` and bold |
| Status | glyph plus word. `▲ waiting` yellow, `● running` green, `✓ done` cyan, `✕ failed` red, `■ stopped`, `‖ paused`, `· idle`, `· dormant` gray | glyph and word |
| Header row | upper-case words, `dimColor`, no background, no underline | upper case |
| Scroll position | right end of the footer rule: `12-28 of 50`, shown whenever the list has rows | text |
| Footer rule | `─`, `color="gray"` | |
| Active tab | `[Projects]`, `color="cyan"`, bold. Others padded ` Projects `, dim, so nothing shifts | brackets |
| Idle, stopped, dormant rows | `dimColor` unless selected | |
| Cut text | `…` | |

Tab labels: long at inner 60 and up, with one space between segments (59 cells). Short (`Proj Agents Reg Ledger Queue Qs`) below 60, no space between segments (38 cells). Check that a plain `Button` with `hotkey` adds no visible cells; if it does, subtract them.

### Keys

Lists: up/down or j/k move, Enter opens, a click selects and opens. No list has an `Input`. Do not take j/k or Enter while a banner button waits. Keep the selection by row identity, not index, because the board refreshes every 6 s. The window moves only when the selection would leave it.

---

## Layout A: quiet table (recommended)

One row per item, aligned columns, a header. Enter replaces the list with a detail view.

- Components: `Box` rows of fixed-width `Text`, row `Button`, footer `Text`, detail `Markdown` and `Input`.
- States: empty (one line), loading (`loading…` in place of the empty line until the first read ends), error (no home: the existing `NO_HOME` line; a failed send or cleanup: the existing toast).
- Trade-off: the most rows and the calmest screen, but the summary needs one Enter.

### Projects, 68

```
█ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀                                    10:30
█▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █  v0.3.3  ▲ 1

    PROJECT             STATE    NOTE                            AGE
  ▲ docs-site           waiting  Which count should it show?      2h
▌ ● shop-api            running  Time the test query              4m
  ✓ notes-cli           done     Review the branch and push it   30m
  ■ toy-game            stopped                                   2d
  · old-prototype       dormant



── 3 today · 1 queued · cleanup ──────────────────────── 1-5 of 5 ──
[Projects]  Agents   Registry   Ledger   Queue   Questions
```

Order: waiting and failed, running, done (to review), idle, other. The "9 idle" fold goes away; the window handles length. A done result not yet opened keeps a bold name.

### Agents, 68 (title block omitted here and below)

```
    PROJECT             STATE    LV  DOING                       AGE
▌ ● shop-api            running  L1  Time the test query          4m
  ▲ docs-site           waiting  L2  Asked about redirects        2h
  ✓ notes-cli           done     L1  Review the branch           30m



───────────────────────────────────────────────────────── 1-3 of 3 ──
 Projects  [Agents]  Registry   Ledger   Queue   Questions
```

### Ledger, 68 (window shortened, `⋮` stands for more rows)

```
    WHEN         PROJECT           EVENT          OUTCOME
▌ ● 12-22 10:26  shop-api          dispatched     aaaa1111
  · 12-22 10:02  notes-cli         queued         daily cap: 8 of 8…
  ✓ 12-22 09:05  shop-api          finished       done
  ■ 12-21 17:40  docs-site         watchdog-stop  over 30m
    ⋮
───────────────────────────────────────────────────── 12-28 of 50 ──
 Projects   Agents   Registry  [Ledger]  Queue   Questions
```

### Detail: a project that asks, 68

```
← docs-site                                        ▲ waiting 2h · L2

QUESTION
  Should the link check count redirects as broken? (A) count them
  as broken or (B) list them separately.

  A  count them as broken
  B  list them separately

  › pick a letter or type an answer…

SUMMARY
  Fixed three broken links. Twelve redirects remain.
BRANCH
  feature/link-check

  o chat    v peek

── esc back ────────────────────────────────────────────────────────
[Projects]  Agents   Registry   Ledger   Queue   Questions
```

### Empty state (Queue), 68

```

  Nothing is queued.



────────────────────────────────────────────────────────────────────
 Projects   Agents   Registry   Ledger  [Queue]  Questions
```

### Projects, 42

```
█ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀          10:30
█▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █  v0.3.3  ▲ 1

    PROJECT                  STATE     AGE
  ▲ docs-site                waiting    2h
▌ ● shop-api                 running    4m
  ✓ notes-cli                done      30m
  ■ toy-game                 stopped    2d
  · old-prototype            dormant


3 today · 1 queued · cleanup ──── 1-5 of 5
[Proj] Agents  Reg  Ledger  Queue  Qs
```

### Ledger, 42

```
    WHEN   PROJECT           EVENT
▌ ● 10:26  shop-api          dispatched
  · 10:02  notes-cli         queued
  ✓ 09:05  shop-api          finished
  ■ 12-21  docs-site         watchdog-stop
    ⋮
─────────────────────────── 12-28 of 50 ──
 Proj  Agents  Reg [Ledger] Queue  Qs
```

### Columns (all six tabs)

`W` is the inner width. Every row starts with a 4-cell prefix (`▌`, space, glyph, space). Gaps are 2. `flex` takes what is left. Three bands: narrow `W < 60`, medium `60-83`, wide `84+` (100 columns gives 98).

| Tab | Narrow (42) | Medium (68) | Wide (98) | Drops first |
| --- | --- | --- | --- | --- |
| Projects | name flex 23, state 7, age 4 | name 18, state 7, note flex 29, age 4 | name 22, state 7, lv 2, note flex 51, age 4 | lv, then note |
| Agents | project flex 19, state 7, lv 2, age 4 | project 18, state 7, lv 2, doing flex 25, age 4 | project 22, state 7, lv 2, doing flex 51, age 4 | doing |
| Registry | project flex 21, status 11, lv 2 | project 18, status 11, lv 2, last task flex 27 | project 22, status 11, lv 2, last task flex 53 | last task |
| Ledger | when 5, project flex 16, event 13 | when 11, project 16, event 13, outcome flex 18 | when 11, project 22, lv 2, event 19, outcome flex 32 | lv, then outcome and the date part of when |
| Queue | when 5, project flex 27, lv 2 | when 11, project 16, lv 2, reason flex 29 | when 11, project 22, lv 2, reason flex 53 | reason and the date part of when |
| Questions | project 14, question flex 16, age 4 | project 18, question flex 38, age 4 | project 22, question flex 64, age 4 | nothing; question shrinks |

- Narrow `when` is `HH:MM` for today and `MM-DD` for older rows.
- Below `W = 42`, only the flex column shrinks. Below 34, drop `state` or `event` words and keep the glyph.
- Header labels: `PROJECT STATE LV NOTE DOING AGE`, `STATUS LAST TASK`, `WHEN EVENT OUTCOME REASON QUESTION`. `AGE` is right-aligned.
- Status column by tab: Registry shows the raw registry word (`needs-input` is 11 cells) with the matching glyph.
- Ledger glyphs: `●` dispatched, reused, replied, followup, followup-ready, auto-resume; `✓` finished, pushed, pr, merged, confirmed, approved, after-merge ok; `✕` refused, any `failed`, gave-up, pr-conflict; `‖` paused; `■` watchdog-stop; `·` anything else. `finished` with a failed outcome is `✕`.
- Queue glyph is `·`. Questions glyph is `▲`, or `✕` for failed.

### Empty lines

Indented 2, dim, with no header and no position. The footer rule and tab row stay.

| Tab | Line |
| --- | --- |
| Projects | `No projects registered yet.` |
| Agents | `No task sessions running.` |
| Registry | `The registry is empty.` |
| Ledger | `Nothing in the ledger yet.` |
| Queue | `Nothing is queued.` |
| Questions | `No questions waiting for you.` |

On Projects the footer keeps `3 today · 1 queued · cleanup` when the list is empty.

### Detail views

Every detail has the title block, `← name` as a button (hotkey `b`, same as Esc) with status on the right, the content, then the footer rule `esc back` and the tab row. A tab key closes the detail. Esc returns to the list with the same selection and window.

| Tab | Contents, in order | Actions |
| --- | --- | --- |
| Projects | question, options, answer field and approval copy (when waiting or failed); summary; next step; branch; turn time of budget (when running) | `o chat`, `v peek` (when there is an agent), `s pause` then `s pause now?` (when running) |
| Agents | goal; doing now or last said; result summary and next step; task id; started | `o chat`, `v peek`, `s pause` (twice, when running) |
| Registry | path; status; level; last task; task id; session | `o chat`, `v peek` when there is an agent |
| Ledger | date and time; task id; project; level; model; event; full outcome | none |
| Queue | queued at; project; level; brief path (wrapped); full reason | none |
| Questions | same view as a waiting project | option letters, answer field, `c copy approval command`, `o chat`, `v peek` |

- Answer: only in Projects and Questions details. Do not focus the field on open, so `o v s b` work until the owner clicks it or picks an option. Picking an option fills and focuses it, as today.
- Approval copy: the line `c copy approval command`, under the field, only when the question asks for a signed approval. The panel never runs it.
- Tasks today, queued count, cleanup: the Projects footer rule. `cleanup` is a `Button`.
- The tab row must stay visible in details too. Wrap the text to `W - 2` yourself, count the lines, and cut summary first, then next step, then the question, with a `more ▸` button. Options, field and actions are never cut. An expanded `more` may scroll the pane; that is the one case where the tab row can leave view.
- `v peek` opens the unchanged `renderAgent` view.

---

## Layout B: table with a preview strip

A's table, plus a fixed 4-row strip under the list that shows the selected row. Enter still opens the full detail.

- Components: A's, plus a preview `Box` (title rule and 3 `Text` lines).
- States: empty (A's line, no strip), loading (`loading…`), error (as A).
- Trade-off: you can read a summary by moving j/k, but it costs 4 list rows, the screen has two places to look, and long previews are cut twice.
- Columns and drop order: the same as A. The strip is dropped first when `bodyRows < 18`, then note.

### Projects, 68

```
    PROJECT             STATE    NOTE                            AGE
  ▲ docs-site           waiting  Which count should it show?      2h
▌ ● shop-api            running  Time the test query              4m
  ✓ notes-cli           done     Review the branch and push it   30m

── shop-api ────────────────────────────────────────────────────────
  Turn 4m of 30m · L1
  Time the test query
  enter for chat, peek and pause
── 3 today · 1 queued · cleanup ──────────────────────── 1-3 of 3 ──
[Projects]  Agents   Registry   Ledger   Queue   Questions
```

### Agents, 68

```
    PROJECT             STATE    LV  DOING                       AGE
▌ ● shop-api            running  L1  Time the test query          4m
  ▲ docs-site           waiting  L2  Asked about redirects        2h

── shop-api ────────────────────────────────────────────────────────
  Goal: Make the sample search faster
  Doing: Time the test query
  enter for chat, peek and pause
───────────────────────────────────────────────────────── 1-2 of 2 ──
 Projects  [Agents]  Registry   Ledger   Queue   Questions
```

### Ledger, 68

```
    WHEN         PROJECT           EVENT          OUTCOME
▌ ● 12-22 10:26  shop-api          dispatched     aaaa1111
  · 12-22 10:02  notes-cli         queued         daily cap: 8 of 8…
    ⋮
── shop-api ────────────────────────────────────────────────────────
  Task 20261222-1024-faster-search · L1
  Model sonnet
  aaaa1111
───────────────────────────────────────────────────── 12-24 of 50 ──
 Projects   Agents   Registry  [Ledger]  Queue   Questions
```

Detail view and empty state: identical to A.

### Projects, 42

```
    PROJECT                  STATE     AGE
  ▲ docs-site                waiting    2h
▌ ● shop-api                 running    4m

── shop-api ──────────────────────────────
  Turn 4m of 30m · L1
  Time the test query
  enter for chat, peek and pause
3 today · 1 queued · cleanup ──── 1-2 of 2
[Proj] Agents  Reg  Ledger  Queue  Qs
```

### Ledger, 42

```
    WHEN   PROJECT           EVENT
▌ ● 10:26  shop-api          dispatched
  · 10:02  notes-cli         queued
    ⋮
── shop-api ──────────────────────────────
  Task 20261222-1024-faster-search
  L1 · sonnet
  aaaa1111
─────────────────────────── 12-24 of 50 ──
 Proj  Agents  Reg [Ledger] Queue  Qs
```

---

## Layout C: two-line rows

No header. Line 1 is the name with status at the right; line 2 is a dim note.

- Components: A's, with each row a two-line column `Box`.
- States: empty, loading and error as A.
- Trade-off: the softest look and the longest notes at 44 columns, but half as many rows, and Ledger and Registry stop reading as tables. It also does not meet "aligned columns with a header row" as well as A.
- Columns: prefix 4, name flex, then right-aligned meta. Projects and Questions meta is state 7 + age 4 (13 cells); Agents is state 7 + lv 2 + age 4 (17); Ledger and Queue is when (11, or 5 narrow). Line 2 is `W - 4`. At `bodyRows < 14`, line 2 drops.

### Projects, 68

```
  ▲ docs-site                                          waiting    2h
    Which count should it show?
▌ ● shop-api                                           running    4m
▌   Time the test query
  ✓ notes-cli                                          done      30m
    Review the branch and push it

── 3 today · 1 queued · cleanup ──────────────────────── 1-3 of 3 ──
[Projects]  Agents   Registry   Ledger   Queue   Questions
```

### Agents, 68

```
▌ ● shop-api                                       running  L1    4m
▌   Time the test query
  ▲ docs-site                                      waiting  L2    2h
    Asked about redirects

───────────────────────────────────────────────────────── 1-2 of 2 ──
 Projects  [Agents]  Registry   Ledger   Queue   Questions
```

### Ledger, 68

```
▌ ● shop-api  dispatched                                 12-22 10:26
▌   aaaa1111
  · notes-cli  queued                                    12-22 10:02
    daily cap: 8 of 8 tasks today
  ✓ shop-api  finished                                   12-22 09:05
    done
    ⋮
───────────────────────────────────────────────────── 12-20 of 50 ──
 Projects   Agents   Registry  [Ledger]  Queue   Questions
```

Detail view and empty state: identical to A.

### Projects, 42

```
  ▲ docs-site                waiting    2h
    Which count should it show?
▌ ● shop-api                 running    4m
▌   Time the test query
  ✓ notes-cli                done      30m
    Review the branch and push it

3 today · 1 queued · cleanup ──── 1-3 of 3
[Proj] Agents  Reg  Ledger  Queue  Qs
```

### Ledger, 42

```
▌ ● shop-api  dispatched             10:26
▌   aaaa1111
  · notes-cli  queued                10:02
    daily cap: 8 of 8 tasks today
  ✓ shop-api  finished               09:05
    done
    ⋮
─────────────────────────── 12-20 of 50 ──
 Proj  Agents  Reg [Ledger] Queue  Qs
```

---

## Recommendation

**Layout A.** The complaint is that the panel is ugly, and the fix is one consistent grid with a lot of air: the same prefix, columns, footer and tab row on all six tabs. It meets the "proper list" criterion directly and shows the most rows at 44 columns. Its cost is one Enter to read a summary; B can be added later without changing A's columns.
