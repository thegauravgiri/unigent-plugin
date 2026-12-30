# Handoff
Goal: A project can keep everything unigent makes out of its git history.
Done:
- Registry setting `Records local|commit` (default commit), stored in projects/<name>/records like Work.
- Local mode: dispatch prompt forbids committing records, task-only docs and ignore/lint tweaks; `.agent/` goes into info/exclude under a marker (removed again on commit).
- Guard refuses `git add` / `git commit` that would commit an added or changed `.agent/` file; removals are allowed.
- Hooks copy the whole worktree task folder (except brief copies) to the task home; cleanup collects first.
- Docs, README line and e2e checks for both modes.
Next:
- The team project's existing pull request (see brief) still holds its task files, plan docs and lint ignore line; the setting does not remove them. That is a separate task in that project.
- The setting works only where this code runs (dev-mode, or after a release).
Files touched: see result.md
How to verify:
- env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh   (checks named "records:")
- Negative test: "negative: records: guard refuses a commit with a staged .agent/ file".
Decisions:
- Owner chose "keep" (relayed by the orchestrator): local-mode sessions write to the ignored worktree folder, copied to the task home.
- Worktree folder plus sync instead of direct writes: this session's Write to <git common dir>/unigent/ was refused ("isolated in the worktree"). I did not try a shell write as a way around it. Readers (status, close, cleanup, hooks, panel) work unchanged this way.
- Commit-mode prompt and settings compared before and after, with and without a shared branch: identical.
- The guard covers any `.agent/` folder, as the brief says, so a team's own files under `.agent/` cannot be committed by a local-mode task either.
- A session already open when the setting changes gets the rule in the follow-up text, but keeps its old guard until it is restarted.
- Not tried with a real Claude session; the e2e suite uses the stub CLI.
Open questions:
- The brief copy committed with this task names a real team project, against this repo's CLAUDE.md. History was not rewritten.
