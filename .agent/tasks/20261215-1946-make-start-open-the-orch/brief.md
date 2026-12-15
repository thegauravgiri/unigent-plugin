# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make `./start` open the orchestrator conversation when that conversation is running as a background session, instead of exiting with an error.
Done when:
- Reproduced first: with the home's most recent conversation listed as a background session, scripts/start.sh runs `claude --continue`, which prints "Your most recent conversation is running in the background (session <id>). Use `claude agents` to find and attach to it" and exits.
- start.sh checks `claude agents --json` before continuing. If a session of kind `background` has the home folder as its cwd and is the orchestrator conversation, it runs `claude attach <id>` instead. With several matches, pick the most recent.
- Task sessions (cwd in a project or worktree) are never attached to. Compare resolved paths (symlinks, and Windows paths as start.sh already handles).
- `--new` still starts a fresh session; no background session still runs `claude --continue`; no earlier conversation still starts a new one.
- Negative test: if `claude agents --json` fails, is unsupported, or returns empty or invalid JSON, start.sh falls back to `claude --continue` without its own error.
- Tests for these cases in tests/e2e.sh using its existing claude stub approach; the new background case fails before the fix and passes after. Full suite passes.
Context: seen live on 2026-12-15. `claude agents --json` rows have sessionId, id (short), name, cwd, status, state, kind, pid, startedAt. The live example was name `unigent`, kind `background`, cwd = the home folder, state `done`, status `busy`. Interactive rows have no id. `claude attach <id|name>` opens a background session in the terminal. Branch fix/five-live-bugs is finished but unmerged; keep this change small and independent of it.
Read first: the project's CLAUDE.md, scripts/start.sh, scripts/lib.sh, scripts/py.sh, scripts/watchdog.sh (existing use of claude agents --json).
Tools: bash, git, tests/e2e.sh
Helper: none
Fixes: none
Trial: none
Live change: no
Time check: none
Out of bounds: do not stop, attach to or message any real session; test only with stubs and a temporary home. No unrelated refactoring. No push, no merge.
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
