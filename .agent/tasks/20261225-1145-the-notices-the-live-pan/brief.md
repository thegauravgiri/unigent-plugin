# Task brief
Project: unigent-plugin
Path: <repo>
Goal: The notices the live panel shows above the UNIGENT title ("Switch the main window to <project>" and "Open <project>'s chat in this window?") are drawn as a clear bordered box with a visible close button, and close easily.
Done when:
- Both banners in `panel/register.tsx` (the `#switch` banner around line 1129 and the `#open` banner around line 1100) are drawn inside a box with a border (rounded or single line, the panel's existing colours; readable on the dark highlight), the text inside it as now.
- Each box has a close button "×" at its top right (mouse click works), and Esc closes the banner first when one is shown (a second Esc then goes back as today). The small dim "got it" text is replaced by the × (or kept as a clear secondary button inside the box, not dim plain text).
- The `#switch` banner closes by itself once the owner has switched to the agent and come back (or after the next board refresh where the agent is no longer selected), so it does not keep showing; `bannerRows` stays correct so the list below never overlaps or jumps.
- Context for the owner's question "why can't I open the chat directly": `attachAgent` shows the switch banner instead of running `claude attach` when `selfBackground` is true (the orchestrator itself runs as a background session in the agent view, so there is no terminal to hand over). Keep that logic, but make the banner's first line say it plainly, for example "This unigent runs in the background, so the chat opens through the agent view:" before the steps. If Claude Code offers a supported way to switch the agent view to a given session from a plugin (check the plugin API available to the panel), use it instead of the manual steps and say so in result.md; otherwise keep the steps.
- Tests in `panel/tests/` for: box drawn, × closes it, Esc closes the banner before going back, the switch banner closes after the switch, rows counted right. Type-check and the panel tests pass.
- Commit on the shared working branch as usual for this project (registry Work branch); dev mode is on, so the owner sees it live after reloading the panel.
Context: Owner screenshot: `context/unigent-switch-notice-2026-12-25.png`. Panel code: `panel/register.tsx` (`attachAgent`, `openHere`, `showSwitch`, `dismiss`, `SwitchBanner`, `bannerRows`). The owner runs the orchestrator now as a background session, which is why the chat can't be attached directly; earlier it ran in a normal terminal and "o: chat" attached directly.
Read first: the project's CLAUDE.md
Tools: the project's test and type-check commands
Helper: none, because it is a contained panel change.
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: do not change other panel views, the attach behaviour in a normal terminal, or any owner preference; no release; no push.
Needs owner approval for: push, deploy, delete, release
Final message: use the task result format


Attached files (in <repo>/.git/unigent/tasks/20261225-1145-the-notices-the-live-pan/context/):
- unigent-switch-notice-2026-12-25.png
