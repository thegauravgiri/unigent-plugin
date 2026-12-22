# Plan
1. The pane API has `columns` on `$.ui.open` (engine types, PaneOpenArgs). Ask for 100 on every open of the panel.
2. Work on feature/live-board-lists' tip: task branch feature/live-board-width fast-forwarded to it (the list branch is checked out in another worktree).
3. Add a test that every open passes the width; run `claude plugin test .` (includes the 44-column frames).
