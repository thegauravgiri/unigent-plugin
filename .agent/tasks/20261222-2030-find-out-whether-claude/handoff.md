# Handoff
Goal: Cut repeated information from the live panel: agents folded into Projects, Agents and Registry tabs removed (brief-2040, after the width request of brief.md).
Done:
- Width: all `$.ui.open` calls pass `columns: 100` (host ceiling 45% of the terminal; a dragged width wins; ignored inline).
- Projects rows fold out into lead, helper and session rows (press, Enter, right/left); four tabs; registry fields in the project detail.
Next: owner checks it live; then `git -C /Users/gauravgiri/Developer/unigent-plugin/.claude/worktrees/20261222-1705-redesign-the-unigent-liv merge --ff-only feature/live-board-width` to bring feature/live-board-lists up.
Files touched: panel/, README.md, this task folder.
How to verify: `claude plugin test .`. Negative tests: "an expanded group at 44 columns", "a project with no sessions does not expand". Live: `git checkout --detach feature/live-board-width` where you test, then /unigent.
Decisions:
- One session: one child row. The project line keeps its state and summary, and Enter means the same on every project with sessions.
- The lead's row opens the project's detail (question, answer field, summary). Other sessions and helpers open their own; with no task session, a session's detail also carries the project's summary and registry fields.
- Row note: a waiting project shows its question; otherwise "task · N agents · M working", the task cut first. Narrow panels show "N agents" in an AGENTS column.
- Level left the list; it is in the detail with base, last task, task id, session and path.
- Other open sessions count by working folder. They never change a project's state, raise no toast, are not counted in the status line and /agent skips them.
- Helpers: working if written in the last 2 minutes, or 10 while the lead is working; all of a live session's helpers are listed, with no cap.
- Saved tab "agents" or "registry" from an older version falls back to Projects.
- panel/types holds the plugin's own state contract; board and agents shapes were raised (board-6, agents-5).
Not covered: live key routing (especially arrows), real helper files in the running panel, how long the list gets for a session with very many helpers.
Width notes: the owner's terminal size is unknown; `pane:grow`/`pane:shrink` actions exist, default keys not found.
Open questions: none

## Follow-up (brief-2052): tree indent
Done: child rows in Projects drawn with dim ├─ / └─; the name column absorbs the indent (`tree` in panel/register.tsx, `Item.last` in panel/model.ts).
Decisions: one tree level for lead, helpers and other sessions, as in the brief's example (replaces the helpers' extra space). Below 60 columns the connector starts under the project's mark instead of under ▸.
How to verify: `claude plugin test .`; negative test "an expanded group at 44 columns does not wrap or push the tab row off".

## Follow-up (brief-2055): highlight colours
Done: `HIGHLIGHT` in panel/model.ts (bg #262b36; text #ffffff; green #5fd787, yellow #ffd75f, cyan #5fd7ff, red #ff8787, gray #b2b8c2) on the selected row and the open tab.
Decisions:
- The cause was the named `gray` background, which a theme can draw light (not observed by me).
- The terminal inverts the focused plain Button (plugin API types). A swapped pair keeps its ratio, so both states read; a focused row or tab will look light with dark text. Removing that would need the row to become a card Button, which changes layout.
- The open tab drew no background before; it got one so its ratio holds on any theme.
- Selected rows are not dimmed. Unselected rows, inactive tabs and the title are untouched.
How to verify: `claude plugin test .`; negative: set HIGHLIGHT.bg to '#c0c0c0' and the colour test fails.
