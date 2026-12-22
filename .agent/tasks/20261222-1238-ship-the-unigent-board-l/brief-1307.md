# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Bring the "open in main chat" changes from the working panel into the plugin's `panel/` on the same branch (feature/live-board-panel), so the shipped panel matches the panel now in use.
Done when:
- `panel/register.tsx` has the newer changes from `/Users/gauravgiri/.claude/dev-mods/222c41e5-f6d2-4d75-b072-53e4cae3a1ac/unigent-board/hooks/register.tsx`, keeping this repo's own path handling: unigent home from config, unigent from the plugin's own bin/, no `/Users/` paths. The changes:
  - `attachAgent()` runs `claude attach <id>` through `$.process.run(..., { terminal: true })`. On failure it copies the attach command and shows a toast.
  - Board rows show `open ⤢` (attach, number hotkeys) and `watch ▸` (panel view); needs-you cards show `open ⤢`.
  - In the chat view, `⤢ Open in main chat (o)` is the primary Button. The message Input is a non-autofocused "quick message".
  - A "you sent “…” · delivered HH:MM (how)" line is always shown.
  - The pending echo shows failed sends only.
  - The footer reads `b = board`.
  - Diff the two files to catch anything else that changed since this branch's first commit.
- `claude plugin validate .` passes, `tsc -p panel` is clean, and `claude plugin test .` passes. Add a test that the board draws an `open ⤢` Button for an agent, and that the chat view draws the primary `attach-main` Button.
- Negative test: when `$.process.run` rejects for `claude attach`, the panel does not throw. It copies `claude attach <id>` and toasts. Mock it in the test.
- The README "Live board" section explains open ⤢, that ← then Esc returns to the orchestrator, and that Ctrl+Z must not be used there. CHANGELOG has a 0.3.1 entry, and the version is bumped to 0.3.1.
- The e2e suite still passes; report the totals.
- Commit on feature/live-board-panel. Do not push: the orchestrator pushes.
Context: this branch already ships the panel (task 20261222-1238, commit 24f4875, pushed to origin). The dev-mods copy is the source of the new behaviour; read it, don't edit it.
Read first: the project's CLAUDE.md, this task's previous handoff.md
Tools: claude plugin validate, claude plugin test, npx typescript (tsc), the repo's tests
Helper: none, because this is a small port of working code with tests
Fixes: 20261222-1238-ship-the-unigent-board-l
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: the dev-mods copy (read only); the owner's unigent home; real project data in fixtures
Needs owner approval for: push, deploy, delete, production changes (the orchestrator pushes this branch on the owner's request)
Final message: use the task result format
