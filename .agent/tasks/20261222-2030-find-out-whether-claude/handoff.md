# Handoff
Goal: Let the live panel use more width, if the pane API allows it.
Done:
- All five `$.ui.open` calls pass `columns: 100`; a test checks the /unigent open; one README paragraph.
Next: owner checks it live; then feature/live-board-lists can be fast-forwarded: `git -C /Users/gauravgiri/Developer/unigent-plugin/.claude/worktrees/20261222-1705-redesign-the-unigent-liv merge --ff-only feature/live-board-width`
Files touched: panel/register.tsx, panel/tests/home.test.tsx, README.md, this task folder.
How to verify: `claude plugin test .`; negative test: the 44-column frames and the 80-row ledger test in panel/tests/render.test.tsx. Live: `git checkout --detach feature/live-board-width` where you test, then /unigent.
Decisions:
- What limits the width: docked (fullscreen, 110+ columns) the host picks its own share unless the plugin asks or the person drags; 45% of the terminal is the ceiling for both. Inline (otherwise) `columns` is ignored.
- So the panel cannot be dragged past 45%. Beyond that, the only levers are a wider terminal or a smaller font. The types also name a "full" placement (whole window, until Esc or typing); not used, since it is a different behaviour from a side panel.
- 100: the widest layout the render tests cover. It reaches that from about 223 terminal columns; below, the 45% cap applies.
- Branch: the list branch is locked in its own worktree, so the work is on a new branch containing it. The merge into main therefore carries the whole redesign.
- "panel/types" holds only the plugin's state contract; the API evidence is from the engine's generated types (plugin-authoring skill, PaneOpenArgs).
- The binary names `pane:grow` and `pane:shrink` key actions; I did not find their default keys.
- Not covered: the owner's terminal width and layout are unknown, and I have not seen why their drag stops.
Open questions: none
