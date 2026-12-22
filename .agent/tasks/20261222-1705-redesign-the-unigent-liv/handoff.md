# Handoff
Goal: Redesign the live panel so all six tabs are clean lists the owner can work with, under the rainbow title.
Done:
- Layout A (quiet table) from mockups.md, chosen in decision.md. Columns, rows and heights are worked out in panel/model.ts; panel/register.tsx draws them and holds the key, focus and wheel hooks.
- Title gradient taken from the paused task's uncommitted work; its worktree was only read. One-line title below 42 inner columns (a 44-column pane still has the full one).
- Queue tab: main never showed a queue row, because dispatch.sh writes date and time in one cell and the panel expected a bare date. Fixed and tested.
- Peek: the header wrapped at 70 columns on main too; fixed. Esc now leaves peek.
- README "Live board" rewritten. No version bump and no CHANGELOG entry: this is not a release.
Next: the owner looks at it in the live terminal; then merge; then a release if wanted.
Files touched: panel/, README.md, this task folder.
How to verify: `claude plugin test .` (2 s). Negative tests: 80 ledger rows at 44 columns, letters typed in an answer field do not switch tabs, keys under a banner are not taken, a question with four options on a 14-row pane keeps the tabs.
In the live terminal: click a row, hold `j` past the bottom (one highlight only); open a question, press Enter and type "apple" (no tab may switch); press Esc.
Decisions:
- The tab letters come from a `ui.key` hook, not from `hotkey`: a hotkey button draws "p: Projects", and that made the tab row wrap at 44 columns.
- Answer fields live only in details, so j/k never collide with typing. In a question Enter goes to the field; option letters are click targets, because `a` is Agents.
- Any focused button loses the focus when the selection or the tab moves. Before this, Enter could run `cleanup` after the highlight had left it.
- A question shows whole paths, names with underscores and table rows, since the owner decides from that text.
- The old "N idle" fold is gone: the list scrolls instead.
- Kept as they are: `1-8 of 8` when all rows fit, times for today and dates for older rows in the narrow Ledger, `more ▸` directly under the last field on very short panes.
- Design system: no preference file or design system in this repo. The question is in result.md.
Not covered: live key and focus routing, real colours (the gray selected row with coloured words), and whether the engine moves the focus to a row that is drawn a moment later (its docs say it waits).
Left behind: the builder's worktree .claude/worktrees/agent-afc04d230c113f01b still holds its uncommitted copy. All of it is on this branch, so it can be removed when the owner agrees.
Open questions: see result.md.
