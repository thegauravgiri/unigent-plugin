# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Redesign the unigent live panel (panel/register.tsx) so all six tabs are clean, properly laid-out lists that you can interact with, with the colourful block-letter title. The owner finds the current panel ugly.
Done when:
- Title: the colourful pixel-letter UNIGENT title with a left-to-right rainbow gradient (red, orange, yellow, green, cyan, blue), the version beside it and the clock on the right, as in context/panel-padding-2026-12-22.png. A paused task left an uncommitted start on this in /Users/gauravgiri/Developer/unigent-plugin/.claude/worktrees/20261222-1622-add-even-inner-padding-a (git -C /Users/gauravgiri/Developer/unigent-plugin/.claude/worktrees/20261222-1622-add-even-inner-padding-a diff -- panel/); reuse it if it is sound. The original title code is in /Users/gauravgiri/.claude/local-plugins/unigent-board.old (read only). Below about 44 columns it falls back to a compact title without wrapping.
- Each tab (Projects, Agents, Registry, Ledger, Queue, Questions) is a proper list: aligned columns with a header row where useful, status shown by colour or icon, consistent spacing, and long text cut with "…". The selected row is highlighted. Up/down (or j/k) moves the selection, Enter opens a detail or peek view for the row, Esc goes back, and the tab keys p/a/g/l/u/q plus clicks still switch tabs. Empty views show one calm line.
- The tab row stays at the bottom and is always visible; long lists scroll or page instead of pushing it off (negative test: 80 ledger rows at 44 columns).
- Process: a designer proposes 2 or 3 layouts in text mock-ups; pick one with reasons; a builder implements it; a separate critic or verifier reviews the rendered frames at 44, 70 and 100 columns against these criteria and lists what is ugly or broken; fix and review again, at most 2 rounds. Put the mock-ups and the critique in the task folder.
- claude plugin test . passes, with new render tests for selection movement, Enter/Esc, each tab's empty state and the narrow fallback. The result includes final text frames of each tab at 70 columns.
- On a new branch from main (main = 3e7e0e6). No push.
Context: The panel is loaded straight from this repo (claude plugin list: unigent@unigent 0.3.3). The old unigent-board@inline plugin that used to draw over it has been retired. Earlier notes: root padding props were ignored by the render test (margins on nested boxes work), and keep the test state fall-through (next(e)) for keys a test does not seed. Read the previous task's handoff (20261222-1622-add-even-inner-padding-a).
Read first: the project's CLAUDE.md, the previous task's handoff.md
Tools: claude plugin test ., tsc -p panel (environment errors existed before this change), git
Helper: none (L3: designer, builder, verifier as subagents)
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the full plugin test run; time one run before you plan the review rounds
Out of bounds: anything under ~/.claude (read only); main directly; the data files (registry.md, ledger.md, queue.md) are only read, never written; no push; version bump only if the repo's release rules require it
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format


Attached files (in /Users/gauravgiri/Developer/unigent-plugin/.git/unigent/tasks/20261222-1705-redesign-the-unigent-liv/context/):
- panel-padding-2026-12-22.png
- panel-after-merge-2026-12-22.png
