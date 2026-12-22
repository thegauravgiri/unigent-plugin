# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Add a row of view tabs fixed along the bottom of the unigent panel, so the owner can switch the panel's main area between views with one click or key.
Done when:
- The tab row sits at the bottom inside the panel's padding: Projects, Agents, Registry, Ledger, Queue, Questions. The active tab is clearly marked.
- Projects is the default and shows the current rows unchanged. Agents lists task sessions (name, level, state, time). Registry shows the registry table. Ledger shows the most recent ledger entries, newest first. Queue shows queued work. Questions shows waiting questions. Use the data sources the panel already reads, or the unigent commands' output; no new file formats.
- Switching works by mouse click and by a keyboard shortcut, if the panel API supports keys; say which keys in the result.
- Long content fits the panel width (cut with "…") and scrolls or truncates instead of pushing the tab row out of view (negative test: a ledger with many entries in a narrow 44-column panel still shows the tab row).
- An empty view says so in one line, e.g. "No queued work" (negative test: an empty queue).
- The existing plugin tests pass, and new render tests cover the tab switch and the narrow case.
Context: Commit on the same branch as the padding task: feature/inner-panel-padding (built on the local feature/live-board-panel, 0.3.3). Its handoff has the padding notes. Note from that task: root padding props were ignored by the render test; margins on nested boxes worked.
Read first: the project's CLAUDE.md, the previous task's handoff.md
Tools: claude plugin test ., tsc -p panel
Helper: none, because this is one panel file area with its own render tests
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: do not change main or feature/live-board-panel directly, the title art or the colours; the panel reads data and never writes the registry, ledger or queue; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
