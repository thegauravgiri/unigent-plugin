# Facts for the designer, builder and verifier

## Data each tab has (types in panel/types/index.d.ts)
- Projects: `board.projects` (name, status, level, task, summary, question, nextStep, resultStatus, resultAt, branch) joined with the project's running agent; `kindOf` gives needs / running / review / idle / other.
- Agents: `agents` (project, name, taskId, level, state, startedAt, goal, last, resultSummary, resultNext).
- Registry: `board.projects`, the raw registry row (name, status, level, task, session, taskId, path).
- Ledger: `lists.ledger`, newest first, at most 50 rows read. Cells: 0 date, 1 time, 2 task id, 3 project, 4 level, 5 model, 6 event, 7 outcome. (Matches scripts/lib.sh `ledger`.)
- Queue: `lists.queue`. Real cells (scripts/dispatch.sh:164): 0 "YYYY-MM-DD HH:MM" in one cell, 1 project, 2 level, 3 brief path, 4 reason. Bug today: buildLists accepts only a bare date in cell 0, so queue rows never show. Fix it, with a test that reads a real queue.md row.
- Questions: the `needs` group (question, options from `optionsOf`, answer field, approval command copy).

## Limits of the drawing engine
- Terminal cells only: Box, Text, Button, Input, Markdown, Progress. Text has color, backgroundColor, bold, dimColor, wrap. Glyphs must be one cell wide.
- Inner width is `bodyColumns - 2` (one cell of padding each side; the title block keeps a blank line above). Root padding props were ignored by the render test; margins on nested boxes work.
- `e.props.scroll.bodyRows` is the pane's height in rows, so the list can compute its own window and the tab row can stay at the bottom.
- A hook on `ui.key` for component Pane hears keys before anything on screen handles them, including letters typed in an Input. So j/k and Enter must not be taken while an Input is on screen or a banner button waits. Esc is taken only when a detail is open.
- A Button's `hotkey` works while the pane has the focus. Tabs: p a g l u q. In a detail: o chat; peek cannot use p (that is the Projects tab).

## Must stay available (in the row's detail view)
Projects: summary, next step, branch, chat, peek, pause (asks twice) while running. Questions and waiting projects: question text, options, answer field, approval command copy. Somewhere calm: tasks today, queued count, cleanup, the clock as refresh button. The agent peek view (`renderAgent`) stays as it is.

## Testing key presses (probed by the lead, works)
The test kit cannot raise `ui.key` (`ui.key()` on a mounted drawing reaches only `Client` elements). `on('ui.key', { component: 'Pane', requestId: PANE, key: 'down' }, handler)` does load, one registration per key name; returning `{}` takes the key, `next(e)` lets it go on. Special names: up, down, return, escape, pageup, pagedown, home, end; letters as typed.
To test the real hook:
1. `import { register } from '../register'` and call it with a fake `on` that collects `[event, matcher, handler]`.
2. Keep one Map store. Serve the mounted drawing with `on('state.get', (_, e) => ({ value: store.get(e.key) ?? { version: 0 } }))` and `on('state.set', ...)`, which stores `{ value: e.value, version: old + 1 }` and answers `{ value: { isSet: true, version } }`. `value` is `{ shape, value }`.
3. Call the handler with a fake `$` whose `state.get(ref)` and `state.set(ref, value, opts)` use the same store.
4. The drawing does not redraw by itself in this setup: call `ui.redraw({ ...props, title: 'x' })` with changed props, then `ui.drawn()`.
Not covered by any test: how the live terminal routes real key presses. Say so in the result.
