# Handoff
Goal: make the plugin's `panel/` the single source of the live board.
Done: 0.3.0 and 0.3.1 (see git log), then 0.3.2: background-orchestrator detection and switch banner, confirm banner with `Open now`, press handlers that return at once, `startPolling` on first use outside the orchestrator, tests, README with "Upgrading from the local copy", CHANGELOG.
Next: install 0.3.2; remove `CLAUDE_CODE_PLUGIN_DIRS` / `CLAUDE_CODE_PLUGIN_DIR_WATCH` and `~/.claude/local-plugins/unigent-board` (owner's step, not done here); check `open ⤢` in a terminal and in a background orchestrator. The older `~/.claude/dev-mods/.../unigent-board` copy also still exists.
How hooks modules load: an enabled plugin's `hooks/hooks.json` `"modules"` entry (here `../panel/register.tsx`) is loaded by Claude Code in each session where the plugin is enabled; no settings env is needed (`CLAUDE_CODE_PLUGIN_DIRS` is only for unpacked folders). Checked: `claude plugin marketplace add <checkout>` + `install unigent@unigent` in a temp HOME, then `claude -p /unigent` in another folder; the debug log showed `hooks module unigent@unigent loaded` and `admitted`. Task sessions use the same user settings, and unigent's `--settings` for them does not disable plugins. Caveats: the log shows installed plugins' modules are behind a remote rollout flag (`tengu_plugin_hooks_modules`); the check used a folder marketplace, not the GitHub one, and `-p`, not a `--bg` task session.
How to verify:
- `claude plugin validate .`, `claude plugin test .` (negative test: "no home (...)" in panel/tests/home.test.tsx)
- `tsc -p panel` (needs `.claude-plugin/types/`; I copied a local mod's in, then removed them)
- `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`
Decisions:
- Beyond the source: (1) a second caller of `refreshAgents` now waits for the running refresh, because the first `/agent` in an agent session could read an empty list; (2) a failing clipboard copy after a busy refusal is swallowed.
- Orchestrator detection stays the repo's (real path of session cwd equals the configured home), not a string compare with a fixed path.
- The press-budget test makes `claude attach` sleep on `mock.clock`; a plain never-settling promise hangs the kit's press even for a correct handler. Checked that it fails if the handler awaits.
- 0.3.1's "refused attach copies the command" now holds only while Claude is busy; other refusals show the switch banner, as the source does.
- A pane left open across a reload outside the orchestrator no longer resumes polling until `/unigent` or `/agent` (as the source).
Not tested: real handover, real background orchestrator, Windows, Linux.
Open questions: none
