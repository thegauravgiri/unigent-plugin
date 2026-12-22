# Task brief: ship the minimal board redesign in the plugin panel (0.3.3)

Fixes: 20261222-1238-ship-the-unigent-board-l
Level: L1
Helper: none
Checks: full
Live change: no

## Objective
The owner found the board cluttered. A designer and a critic agreed on a minimal redesign, which is now built and approved in the copy in use:
`/Users/gauravgiri/.claude/local-plugins/unigent-board/` (`hooks/register.tsx`, `types/index.d.ts`, `tests/render.test.tsx`).
Bring that redesign into the plugin's `panel/` on branch `feature/live-board-panel`, and release it as 0.3.3.

## Keep from 0.3.2
`panel/` has changes that the local copy may lack:
- the session.start / home guard and lazy polling;
- the press budget;
- the no-home line;
- anything `panel/tests/home.test.tsx` covers.

Merge carefully: take the local copy's rendering (`renderBoard`, `renderAgent`, the banners, and the new helpers `fit`, `fitLeft`, `dropTables`, `prose`, `onlyRow`, `clockToday`, `activityWords`, `basenames`, the word-boundary `clip`, and the `firstSentence` fix). Keep 0.3.2's own logic for everything else. Also add the type field `LiveAgent.turnAt?: number`.

## Design rules (approved; keep exactly)
- One line per project: glyph, name, activity, age on the right. There are no section headers, no borders, no level on rows, and no hotkey numbers.
- Clicking a row expands it, and only one row is expanded at a time. The expanded row shows the summary (≤ 3 lines), `Next:` (≤ 2), the branch, then the verbs `chat` (o), `peek` (p) and, while running, `pause`.
- Yellow is used only for needs-you; green only for the running `●`; cyan only for verbs, option letters and the expanded name; red only for a failed send.
- Needs-you item: the question is capped with `more ▸`, options appear one per line, and an Input is labelled `›`. `n` focuses the first answer.
- Idle is folded as `N idle ▸`, sorted most recent first, with `N tasks today · cleanup` at the bottom.
- Peek view: two header lines and 5-column event tags. The brief is folded, tool runs ride on the previous message, and only the last 10 events show. The bottom is an Input, then `chat (o)  back with ← then Esc`.

## Done when
- `claude plugin validate` passes. `tsc -p panel` is clean. `claude plugin test .` passes, with the render tests updated to the new design and synthetic fixtures only.
- e2e still passes.
- The version is 0.3.3 in plugin.json, with a CHANGELOG entry.
- Negative test: a render test asserts the board has no `RUNNING` or `TO REVIEW` headers, no `open ⤢` and no `[2]`, and that a collapsed row has no `chat` verb.
- Committed on `feature/live-board-panel`. Do not push.

## Out of bounds
- Never copy `tests/fixtures.ts` from the local copy: it holds real client data. Use synthetic fixtures only.
- Do not touch main. Do not push. Do not change `~/.claude/settings.json` or the local copy.
