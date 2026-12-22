# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Find out whether Claude Code's pane API lets the unigent panel be wider (a default width, a min or max, or a user-resizable limit), and if it does, let the panel use more width.
Done when:
- The result states what limits the panel's width today, with evidence: the pane registration call in panel/register.tsx, the plugin API types in panel/types, and Claude Code's plugin or pane docs if available locally (claude --help, the plugin-authoring skill, the types). The plugin itself only reads bodyColumns, with a 28-column minimum and no maximum.
- If the API has a width or size option: set a wider default (or remove our own cap) on feature/live-board-lists, add or adjust a render test, and say what the owner should see.
- If there is no such option: change no code, and say so plainly, with the host's rule if it can be found (for example "the pane takes at most N% of the terminal") and what the owner can do instead.
- Negative test: the 44-column narrow layout still renders without wrapping.
- claude plugin test . passes.
Context: The owner says they cannot drag the panel wider. The redesign (this task) is on feature/live-board-lists; the main checkout at the project path is detached at 17b865e for the owner to test.
Read first: the project's CLAUDE.md, this task's handoff.md
Tools: claude plugin test ., git
Helper: none, because this is a small API lookup plus maybe a one-line change
Fixes: 20261222-1705-redesign-the-unigent-liv
Trial: none
Checks: light
Live change: no
Time check: none
Out of bounds: anything under ~/.claude (read only); main; the main checkout's HEAD; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
