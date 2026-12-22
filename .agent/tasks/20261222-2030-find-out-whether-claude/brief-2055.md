# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make the highlighted (selected) row in the live panel readable. Today its light background makes white text and the coloured status icons (blue ● running, yellow ▲ waiting, green ✓, red ✕) hard to see.
Done when:
- The selected row uses a subtle dark highlight (for example a dark grey or dim blue background a step lighter than the panel), or another treatment such as bold or inverse only on the ▌ marker. White text and every status colour on it are clearly readable; aim for a contrast ratio of at least 4.5:1 for text against the highlight. Give the colours you chose and their ratios in the result.
- The same check holds for tree child rows, the active tab in the tab row and any other place that draws text on a background colour.
- Negative test: a render test that fails if the selected row's background equals or is near white or light grey, or if any status colour on it falls below the ratio you set.
- claude plugin test . passes.
Context: Same branch, feature/live-board-width; continue in this session. The owner is happy with the tree layout; change only colours.
Read first: this task's handoff.md
Tools: claude plugin test ., git
Helper: none, because this is a colour change
Fixes: none
Trial: none
Checks: light
Live change: no
Time check: none
Out of bounds: the layout, the tree, the rainbow title; anything under ~/.claude; main; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
