# Task result
Status: done
Summary: The pane API has a width request (`columns` on `$.ui.open`, host ceiling 45% of the terminal, a dragged width wins), and the panel now asks for 100 columns on every open. It is committed on feature/live-board-width, on top of feature/live-board-lists, which I did not move (it is checked out in another worktree).
Evidence: Claude Code 2.1.355 types, `PaneOpenArgs.columns`: "at most 45% of the terminal's columns and at least 24"; today's register.tsx passed only id/title/focus and has no cap of its own (only the 28-column minimum).
`claude plugin test .` 67 pass, 0 fail, after merging origin/main (includes the 44-column no-wrap frames); not checked in a live terminal.
Files changed: panel/register.tsx, panel/tests/home.test.tsx, README.md, .agent/tasks/20261222-2030-find-out-whether-claude/
Branch: feature/live-board-width
Open questions: none
Next step: In a fullscreen terminal of 110+ columns, run this branch and reopen the panel: it should open about 45% of the terminal wide (up to 100 columns); if it does not, drag it wider once, because a kept drag width overrides the request.
Lesson candidate: A Claude Code pane's dock width is set with `columns` on every `$.ui.open` (max 45% of the terminal; the owner's dragged width wins).
