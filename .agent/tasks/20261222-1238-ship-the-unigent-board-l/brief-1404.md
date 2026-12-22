# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make the plugin's `panel/` the single, complete source of the live board (release 0.3.2), so the board ships only with the unigent plugin and the owner can drop the local copy.
Done when:
- **Bring in the latest changes.** `panel/register.tsx` gets every change from the copy the owner runs today: `/Users/gauravgiri/.claude/local-plugins/unigent-board/hooks/register.tsx`. Diff the two; this branch's version is the base. Keep this repo's own path handling: home from unigent config, unigent from the plugin's own bin/, no `/Users/` paths. The changes since 0.3.1:
  - **Background orchestrators.** Detect when the orchestrator itself runs as a background session (the `claude agents` row for its own sessionId has `kind: background`). In that case `open ⤢` shows a "switch through the agent list" banner (`switchBanner`) instead of handing over the terminal.
  - **Confirm before opening.** In a foreground terminal, `open ⤢` first shows `openBanner`: how to come back (← then Esc), not to pick "unigent" in the list, not to use Ctrl+Z. Its `Open now` button runs `openHere()`, which does the terminal handover.
  - **Buttons never hold a press open.** Every slow press handler (attach/openHere, retry send, refresh, cleanup, pause) starts its work with `void` and returns at once. A press must answer within 10s.
  - **Quiet in agent sessions.** The board opens and polls at start only in the orchestrator (session cwd = the unigent home). In any other session it only registers `/unigent` and `/agent`, and starts polling on first use (`startPolling`, guarded so it runs once).
- **The plugin's panel loads in every session the plugin is enabled in,** including task sessions, with no settings env needed. Confirm how a plugin's `hooks.json` modules load, and state it in handoff.md.
- **Checks:**
  - `claude plugin validate .` passes, `tsc -p panel` is clean, `claude plugin test .` passes.
  - New tests: (a) a press on `open-now` resolves within the press budget, with `$.process.run` mocked to never resolve; (b) a session.start whose cwd is not the home opens no pane and starts no timers; (c) a background orchestrator gets the switch banner after `open ⤢`.
- **Negative test:** with the unigent home not configured, `/unigent` still shows the "run /unigent:setup" line and nothing throws.
- **Docs:**
  - README "Live board" says: the board comes with the plugin; it opens itself in the orchestrator; `/unigent` opens it in any agent session; how to go back (← then Esc); background vs terminal orchestrator.
  - Add an "Upgrading from the local copy" note: remove `CLAUDE_CODE_PLUGIN_DIRS` and `CLAUDE_CODE_PLUGIN_DIR_WATCH` from `~/.claude/settings.json` and delete `~/.claude/local-plugins/unigent-board`.
  - CHANGELOG gets 0.3.2; bump the version.
- **e2e suite passes;** give the totals. Commit on `feature/live-board-panel`. Do not push: the orchestrator pushes.
Context: same branch as tasks 20261222-1238 and its 0.3.1 follow-up (commit 1525e68, pushed). The local copy is the source of the new behaviour: read it, don't edit it.
Read first: the project's CLAUDE.md, this task's previous handoff.md
Tools: claude plugin validate, claude plugin test, npx typescript (tsc), the repo's tests
Helper: none, because this is a port of working code with tests
Fixes: 20261222-1238-ship-the-unigent-board-l
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: the local copy and the owner's settings.json (read only); the owner's unigent home; real project data in fixtures
Needs owner approval for: push, deploy, delete, production changes (the orchestrator pushes this branch on the owner's request)
Final message: use the task result format
