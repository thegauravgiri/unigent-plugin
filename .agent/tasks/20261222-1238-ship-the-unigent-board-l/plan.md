# Plan: ship the live board inside the plugin
1. Layout: source in `panel/` (register.tsx, types/, tests/); `hooks/hooks.json` gets `"modules": ["../panel/register.tsx"]` (validated: loads beside commands/ and command hooks). `panel/` is not a plugin itself, so tests run as `claude plugin test .`; `tsc -p panel`.
2. Port: state plugin name `unigent`; home from UNIGENT_HOME or ~/.config/unigent/home; binary `$.plugin.root/bin/unigent` run via bash; transcripts under $HOME/.claude/projects via `$.fs`; synthetic names in comments.
3. No home: one-line "unigent home not set up: run /unigent:setup", no throw.
4. Auto-open and polling at session start only in the orchestrator session (cwd = home); elsewhere after /unigent or /agent.
5. Tests with invented fixtures (render scenes, negative test, path resolution). README "Live board", CHANGELOG 0.3.0, plugin.json 0.3.0, e2e checks.
6. Verify: validate, plugin test, tsc, grep /Users/, e2e; merge origin/main; result.md, handoff.md.
