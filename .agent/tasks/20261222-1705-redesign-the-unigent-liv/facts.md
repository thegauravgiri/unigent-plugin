# Facts for the designer, builder and verifier

## Data each tab has (types in panel/types/index.d.ts)
- Projects: `board.projects` (name, status, level, task, summary, question, nextStep, resultStatus, resultAt, branch) joined with the project's running agent; `kindOf` gives needs / running / review / idle / other.
- Agents: `agents` (project, name, taskId, level, state, startedAt, goal, last, resultSummary, resultNext).
- Registry: `board.projects`, the raw registry row (name, status, level, task, session, taskId, path).
- Ledger: `lists.ledger`, newest first, at most 50 rows read. Cells: 0 date, 1 time, 2 task id, 3 project, 4 level, 5 model, 6 event, 7 outcome. (Check scripts/lib.sh `ledger` for the real columns.)
- Queue: `lists.queue`, cells read from queue.md. (Check its header row in templates/home for the real columns.)
- Questions: the `needs` group (question, options from `optionsOf`, answer field, approval command copy).

## Limits of the drawing engine
- Terminal cells only: Box, Text, Button, Input, Markdown, Progress. Text has color, backgroundColor, bold, dimColor, wrap. Glyphs must be one cell wide.
- Inner width is `bodyColumns - 2` (one cell of padding each side; the title block keeps a blank line above). Root padding props were ignored by the render test; margins on nested boxes work.
- `e.props.scroll.bodyRows` is the pane's height in rows, so the list can compute its own window and the tab row can stay at the bottom.
- A hook on `ui.key` for component Pane hears keys before anything on screen handles them, including letters typed in an Input. So j/k and Enter must not be taken while an Input is on screen or a banner button waits. Esc is taken only when a detail is open.
- A Button's `hotkey` works while the pane has the focus. Tabs: p a g l u q. In a detail: o chat; peek cannot use p (that is the Projects tab).

## Must stay available (in the row's detail view)
Projects: summary, next step, branch, chat, peek, pause (asks twice) while running. Questions and waiting projects: question text, options, answer field, approval command copy. Somewhere calm: tasks today, queued count, cleanup, the clock as refresh button. The agent peek view (`renderAgent`) stays as it is.
