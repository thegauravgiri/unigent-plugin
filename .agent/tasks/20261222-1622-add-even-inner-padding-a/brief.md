# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Add even inner padding around the whole unigent status panel (the side panel with the block-letter UNIGENT title, version, clock, task rows and "N idle" line), so its content no longer sits flush against the edges.
Done when:
- The title, rows and "N idle" line have clear space on the left; the right column (time ago such as "27s", the clock "16:22") no longer touches the right edge; the title has space above it. Use the same padding on every side, about one character or line, matching how the panel is drawn (terminal cells or CSS).
- Long rows still shorten with "…" within the narrower width. They must not wrap or overflow (negative test: render with a long task summary and a narrow panel).
- The close "×" stays reachable and inside the panel.
Context: The attached screenshot (context/panel-padding-2026-12-22.png) shows the current panel. Its content touches the left, right and top edges. The previous task changed this panel's title (block letters); the attached handoff covers it.
Read first: the project's CLAUDE.md
Tools: the project's own build or render or test commands
Helper: none, because this is a small layout change
Fixes: none
Trial: none
Checks: light
Live change: no
Time check: none
Out of bounds: do not change colours, the title art, the row content or the plugin version unless the project's release rules require a bump; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format


Attached files (in /Users/gauravgiri/Developer/unigent-plugin/.git/unigent/tasks/20261222-1622-add-even-inner-padding-a/context/):
- panel-padding-2026-12-22.png
