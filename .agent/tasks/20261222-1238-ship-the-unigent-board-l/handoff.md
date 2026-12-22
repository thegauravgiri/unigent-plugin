# Handoff
Goal: ship the unigent board panel inside the unigent plugin with no machine-specific paths.
Done: ported module, types and render test to `panel/`; `hooks/hooks.json` `modules`; home and binary resolution; "not set up" message; synthetic fixtures; new home tests; README "Live board"; CHANGELOG and version 0.3.0; 2 e2e checks and the version check updated. origin/main merged (already up to date).
Next: remove the dev-mods copy (`~/.claude/dev-mods/.../unigent-board`) once 0.3.0 is installed. Until then both register `/unigent` and `/agent` and use the same pane id. Then check that the installed plugin really loads the panel.
Files touched: see result.md.
How to verify:
- `claude plugin validate .`
- `claude plugin test .` (12 tests; negative test: "no home (...): one line, nothing thrown" in panel/tests/home.test.tsx)
- `tsc -p panel` (needs `.claude-plugin/types/`, which Claude Code writes when it loads the mod; gitignored. I copied the dev-mod's copy in for the check, then removed it.)
- `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (about 6 min)
- Live: `claude --plugin-dir <checkout>` in the unigent home, then `/unigent`.
Decisions:
- `panel/` rather than `hooks/`, keeping TypeScript apart from the hook config. It is not a plugin itself, so `claude plugin test panel` refuses; run it from the root (the brief said `<panel dir>`).
- Changed from the dev mod: the board auto-opens and polls only when the session's folder is the unigent home; elsewhere it starts on `/unigent` or `/agent`. Every session, including task sessions, loads the plugin.
- State is now under plugin name `unigent`; binary runs as `bash <plugin>/bin/unigent`; transcripts are found with `$.fs` instead of `find` (honours CLAUDE_CONFIG_DIR); the `command -v unigent` fallback is gone.
- Fixtures are a new invented `panel/tests/fixtures.ts`; the source fixtures were never opened.
Limits:
- Not tested as a marketplace install. The debug log shows installed plugins' hooks modules depend on a rollout flag (`tengu_plugin_hooks_modules`), so on some accounts the panel may not load; commands and hooks are unaffected.
- Not tested on Windows or Linux. No visual check in an interactive terminal; views were drawn by the test renderer.
Open questions: none
