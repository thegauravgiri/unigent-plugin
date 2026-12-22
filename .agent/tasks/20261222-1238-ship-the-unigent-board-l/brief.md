# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Ship the "unigent board" live panel (a Claude Code mod) inside the unigent plugin, so every unigent install gets it with no machine-specific paths.
Done when:
- The panel's source lives in this repo, for example `panel/` or the plugin's own `hooks/` modules, whichever the plugin system loads. Decide which with `claude plugin validate`.
- It loads with the unigent plugin. `claude plugin validate <plugin dir>` passes, and `tsc -p <panel dir>` is clean.
- The plugin's `/unigent` and `/agent <project>` commands open it.
- No hardcoded user paths remain. The unigent home comes from `~/.config/unigent/home`, the way the plugin's own scripts find it, and the `unigent` binary comes from the plugin's own `bin/`. Show this with `grep -rn "/Users/" <panel files>`, which must return nothing.
- `claude plugin test <panel dir>` passes with the render test. Its fixtures must be SYNTHETIC: invented project names, questions and transcripts. Do not copy `tests/fixtures.ts` from the source; that file holds the owner's real client data.
- README gets a short "Live board" section: how to open it, what the sections and hotkeys mean, and that approvals still need `unigent approve`. CHANGELOG is updated and the plugin version bumped (0.2.4 → 0.3.0).
- Negative test: with no unigent home configured, the panel shows a one-line "unigent home not set up: run /unigent:setup" message instead of throwing. Show the test that proves it.
- The existing test suite still passes: `tests/` (e2e and others). Give the totals.
Context: the working panel is at `/Users/gauravgiri/.claude/dev-mods/222c41e5-f6d2-4d75-b072-53e4cae3a1ac/unigent-board/`.
- `hooks/register.tsx` is the module.
- `types/index.d.ts` is its state contract.
- `.claude-plugin/plugin.json` and `hooks/hooks.json` with `{"modules":["./register.tsx"]}` are its plugin files.
- `tests/render.test.tsx` draws each view to ASCII through the engine.

Copy the module, types and render test. Do NOT copy `tests/fixtures.ts`. Hardcoded values to replace: `HOME`, `USER_HOME` and `UNIGENT_CANDIDATES`. The transcript lookup uses `~/.claude/projects`; derive it from the user's home dir via the API, or via `$HOME` through `$.process.run`.

The mod API reference is the plugin-authoring types file the engine lays into a mod's `.claude-plugin/types/` once loaded. Also available: `/private/tmp/claude-501/bundled-skills/2.1.354/4e0f93baab1b0068b49d73ac50006e17/plugin-authoring/types/claude-code.d.ts` and the `reference.md` beside it. Check whether a plugin with `commands/` can also register hooks modules (`hooks.json` `modules`). If both the mod copy and the plugin copy would load, the owner will remove the dev-mods copy afterwards, so mention that in handoff.md.
Read first: the project's CLAUDE.md
Tools: claude plugin validate, claude plugin test, npx typescript (tsc), the repo's test scripts
Helper: none, because this is a port of a working module plus config, verified by validate, tsc and tests
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: `claude plugin test` takes about 20s. The repo's full test suite is the slowest step, so time one test file first.
Out of bounds: the dev-mods copy (read only). The owner's unigent home (`/Users/gauravgiri/uhome`). Real project data in fixtures or docs. Behaviour of the existing scripts, except where the panel needs a read-only helper.
Needs owner approval for: push, deploy, delete, production changes. The owner has already asked for this branch to be pushed once it's done; the orchestrator pushes it, not the session.
Final message: use the task result format
