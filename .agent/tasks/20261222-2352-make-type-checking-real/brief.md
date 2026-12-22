# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make type checking real for the panel, and stop a second plugin from silently drawing over the unigent panel.
Done when:
- Type checks:
  - `tsc -p panel` (or a script such as `npm run typecheck` or `bin/unigent typecheck`) runs on a clean machine with a documented one-step setup: TypeScript as a dev dependency or a pinned npx, the Claude Code plugin types, and jsx set in tsconfig.
  - It reports zero errors on main. Fix real type errors; do not silence them with any or ts-ignore unless one line is truly external, and then say why.
  - The type check runs as part of the test command or e2e, so later tasks cannot skip it, and the README says how to run it.
- Panel clash:
  - On 22 Dec a session-only plugin, unigent-board@inline (loaded through CLAUDE_CODE_PLUGIN_DIRS), registered the same pane id, `unigent-board`, and drew an old board over this one with no warning.
  - When the panel registers or opens and finds another plugin holding the same pane id, it shows a clear one-line warning naming the other plugin and its path, and how to remove it. Use whatever the plugin API offers to detect this (check the types), or have `unigent doctor`/`unigent status` detect it from claude plugin list.
  - Consider a pane id unlikely to clash, if changing it is safe for existing users; say what you chose.
- Negative tests: the clash warning appears in a test with a fake second plugin holding the same id, and does not appear without one; the type check fails on a planted type error.
- `claude plugin test .` and `bash tests/e2e.sh` pass.
- Commit on the shared working branch dev (this project uses it). No push.
Context: The owner checked the redesigned panel in a real terminal and it works. Another task is adding a close-session button to panel/register.tsx at the same time: keep type fixes there small, and expect to merge origin/main before finishing.
Read first: the project's CLAUDE.md, README.md
Tools: claude plugin test ., bash tests/e2e.sh, tsc, git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: anything under ~/.claude (read only); no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
