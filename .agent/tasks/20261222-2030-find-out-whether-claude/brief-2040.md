# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Cut repeated information from the live panel: fold agents into the Projects tab as collapsible groups, and remove the Agents and Registry tabs. Show more in less space.
Done when:
- Tabs left: Projects, Ledger, Queue, Questions. The Agents and Registry tabs, their keys (a, g) and their code are removed. Any registry column that is still useful (for example base branch or last task) shows in a project's expanded or detail view, not in its own tab.
- Projects: one row per project, collapsed by default. It shows the project's state and what it is running in plain words, for example "redesign · 3 agents · 1 working", not the bare level code "L3". Clicking the row (or Enter / → on it) expands it to list that project's agents, one row each: the lead session, any helpers or subagents it started (designer, builder, verifier...) and other open sessions of the project. Each shows its role, state (working / waiting / done / idle) and age, and which ones are working now is obvious at a glance. ← or clicking again collapses it.
- Clicking an agent row (or Enter on it) opens the same detail and actions view that a project row opens today (peek, reply, open, and so on); Esc goes back.
- A project with one session shows that session's line without an extra level of nesting, or with one child row; pick what reads cleaner and say why.
- If unigent has no data on subagents (L3 helpers), list what it does know (sessions from the registry, ledger and live agent list) and say in the result what is missing; do not invent rows.
- Negative tests: in a 44-column panel the expanded group does not wrap or push the tab row off the bottom; a project with no sessions does not expand into an empty group.
- claude plugin test . passes, with tests updated for the removed tabs and new tests for expand, collapse and agent detail. result.md has 70-column frames of Projects (collapsed and expanded), Ledger, Queue and Questions.
Context: Build on feature/live-board-width (the width task, on top of feature/live-board-lists); commit there. This continues the redesign (task 20261222-1705-redesign-the-unigent-liv) and the width check (task 20261222-2030-find-out-whether-claude); read both handoffs. Keep the panel's own terminal look and the rainbow title. Tab row pinned to the bottom.
Read first: the project's CLAUDE.md, both handoffs named above
Tools: claude plugin test ., git
Helper: none, because this is one panel file area with its own render tests
Fixes: 20261222-2030-find-out-whether-claude
Trial: none
Checks: full
Live change: no
Time check: the full plugin test run
Out of bounds: anything under ~/.claude (read only); main; the main checkout's HEAD; the data files are only read, never written; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
