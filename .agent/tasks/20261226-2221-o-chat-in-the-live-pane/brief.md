# Task brief
Project: unigent-plugin
Path: <repo>
Goal: "o: chat" in the live panel switches the main window to the agent's chat directly again, also when the orchestrator runs as a background session in the agent view; the "Switch the main window" instructions appear only if the direct switch really fails.
Done when:
- Owner report: earlier, pressing "o: chat" switched the main chat to the agent at once, and "←, pick unigent" brought them back. Now it only shows the notice telling them to press ← and pick the agent themselves.
- Likely cause (verify): `attachAgent` in `panel/register.tsx` returns early with `showSwitch` when `selfBackground` is true, and `selfBackground` is set from `claude agents --json` (`e.kind === 'background'` for the orchestrator's own session). It is likely that a recent Claude Code update (now 2.1.358) started reporting `kind: 'background'` for this session, so the direct path (`claude attach <id>` via `openHere`) is no longer tried. Check `claude agents --json` output now, the plugin API, and Claude Code's docs/changelog for how a plugin panel can switch the agent view to another session.
- Fix: when running in the background, try the direct switch first (the supported way you find: `claude attach <id>` with `terminal: true` as `openHere` does, or an agent-view switch API if the plugin has one); show the switch notice only when that call fails or is refused, with the reason. In a normal terminal nothing changes.
- Tests in `panel/tests/` for: background mode tries the direct switch first; failure falls back to the notice; normal terminal unchanged. Type-check and panel tests pass.
- Since the real agent view cannot be driven from a test, write in result.md exactly how the owner checks it (reload the panel, press o on a running agent, expect the main window to switch, ← then pick unigent to return).
- Commit on the shared working branch as usual for this project; dev mode is on, so the owner sees it after reloading the panel.
Context: Code: `panel/register.tsx` (`attachAgent` ~line 849, `openHere`, `showSwitch`, `selfBackground` set ~line 707). The previous task boxed the notices (commit 627c917). Claude Code 2.1.358.
Read first: the project's CLAUDE.md
Tools: `claude agents --json`, the project's test and type-check commands
Helper: none, because it is a contained panel change.
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: no other panel views; no owner preferences; no release; no push.
Needs owner approval for: push, deploy, delete, release
Final message: use the task result format
