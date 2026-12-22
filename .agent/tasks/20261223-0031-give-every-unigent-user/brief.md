# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Give every unigent user a place in their own home to keep personal preferences, starting with which git-host account to use per project or group. Nothing personal goes into the plugin.
Done when:
- The plugin has a generic, documented per-user preferences file in the user's home, for example `prefs.md` or `prefs/` with simple key-value lines. It holds no defaults tied to any person. The first supported preference: the git-host CLI account per project, per group or per remote owner. For example:
  - `gh-account: <account>` for remotes owned by `<owner>`
  - a project's registry group mapping to an account
- `unigent push` and `unigent pr` read it. When an account is set for the project, they check the active gh/glab/az account and switch to it (for gh: `gh auth switch -u <account>`; for others, the equivalent or a clear message). They print which account they used, and do nothing extra when no preference is set.
- `unigent prefs` (or similar) shows and sets preferences. The README and docs/spec.md describe the file. The orchestrator text in the plugin (the onboarding and orchestrator instructions) tells orchestrators to record a user's stated preferences there, not in plugin code.
- Negative tests in e2e: with no prefs file, push and pr behave as today; with a pref for an account that is not logged in, they stop with a clear message and do not push under the wrong account.
- `bash tests/e2e.sh` passes. Commit on the shared working branch dev (this project uses it). No push.
Context: One user uses different GitHub accounts for personal and office repos, and other users will have their own preferences. Use only placeholder account names (`personal-account`, `work-account`) in code, tests and docs. Never real usernames.
Read first: the project's CLAUDE.md, docs/spec.md (home layout, push, pr)
Tools: bash tests/e2e.sh, git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the e2e suite
Out of bounds: real account names anywhere in the repo; the panel UI; anything under ~/.claude; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
