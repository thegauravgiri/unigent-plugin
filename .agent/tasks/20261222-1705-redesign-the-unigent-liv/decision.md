# Decision: layout A (quiet table)
Why: one grid on all six tabs, aligned columns with a header, the most rows at 44 columns. B spends 4 rows on a second place to look; C loses the table on Ledger and Registry.

mockups.md, layout A, is the design. Where this file differs, this file wins.

1. **Hotkey width.** The real terminal draws a plain Button with a `hotkey` prop as `p: Projects` (3 extra cells). So the tab Buttons get no `hotkey` prop: the letters come from the `ui.key` hook, and the key letter in each label is underlined (Projects p, Agents a, Registry/Reg g, Ledger l, Queue u, Questions/Qs q). Action buttons in details (chat o, peek v, pause s, copy c, back b) keep the `hotkey` prop and are drawn by the engine as `o: chat`; count those cells. The test renderer must model this prefix, so the frames tell the truth.
2. **Letters typed in a field.** A `ui.key` hook hears keys before an Input does. Keep the ring's element in a module variable from a `ui.focus` hook (always `next(e)`); an answer field's own onInput also marks it as focused; clear it when a detail opens or closes or the tab changes. While an Input has the ring, take only Esc. While a banner (#open, #switch) shows, take nothing.
3. **What is taken.** List: up, down, j, k, pageup, pagedown, home, end, return, tab letters. Detail: escape and tab letters. Peek (renderAgent): escape only, back to where it was opened. Everything else, and any key when there is nothing to do with it, goes to `next(e)`. Keys with ctrl or meta always go on. Return is taken only when the ring is empty, on a row or on a tab; on another button (clock, cleanup) it goes on.
4. **One highlight.** The engine inverts the element with the ring. When the ring is on a row or tab and the selection moves, move the ring to the new row with `$.ui.focus` (not awaited, errors ignored). A `ui.focus` on a row by the person selects that row.
5. **Wheel.** `ui.scroll` on this pane from the person, while a list shows: move the selection by `e.by` and take it. Otherwise `next(e)`.
6. **Height.** Even padding stays: one blank row on top and one below the tab row. The drawn tree must never be taller than `bodyRows` in a list view. Below 16 body rows drop the blank rows first. Placement `inline`: do not pad the list with blank rows (the frame fits the tree). Otherwise pad, so the tabs sit at the bottom.
7. **Selected row.** No gray and no dim text on the gray background: it would vanish.
8. **Compact title** below inner width 42; no line may wrap at any width from 30 up. The waiting count and then the version are dropped when they do not fit.
9. **Identity.** Selection is by row id. If the selected row is gone, select the nearest index; if the open detail's row is gone, show the list. Ledger rows can repeat: the id must stay stable when new rows arrive on top.
10. **Queue bug.** buildLists rejects real queue rows because cell 0 holds date and time. Fix it with a test that reads real queue.md text.
11. Opening a done project's detail marks it as seen (its name stops being bold).
12. `tsc` is not installed here; keep the types in panel/types/index.d.ts correct by hand. No version bump, no CHANGELOG entry (not a release).
