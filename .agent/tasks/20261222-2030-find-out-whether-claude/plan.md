# Plan
1. The pane API has `columns` on `$.ui.open` (engine types, PaneOpenArgs). Ask for 100 on every open of the panel.
2. Work on feature/live-board-lists' tip: task branch feature/live-board-width fast-forwarded to it (the list branch is checked out in another worktree).
3. Add a test that every open passes the width; run `claude plugin test .` (includes the 44-column frames).

# Follow-up (brief-2040): agents folded into Projects
1. Data: leads = unigent task sessions; "session" = other live sessions whose cwd is in a project; helpers = subagents/agent-*.meta.json beside each session's transcript (read only). Registry Base added to the board.
2. model.ts: Projects rows flatten into project + child rows when open; drop agents/registry views and columns; registry fields move into the project detail.
3. register.tsx: expand/collapse (press, Enter, right/left), state in the `expanded` atom; four tabs; stale saved tab falls back to projects.
4. One session: one child row (same interaction everywhere). No session: Enter opens the project detail directly.
5. Update tests, add expand/collapse/agent detail/helper-reading/44-column tests; README; 70-column frames in result.md.
