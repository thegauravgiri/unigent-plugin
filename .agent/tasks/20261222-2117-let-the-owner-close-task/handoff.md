# Handoff
Goal: Let the owner close task sessions by hand from the live panel, and tell task sessions apart by name.
Done:
- `unigent close <project> [session] [--finished] [--list]` (scripts/close.sh): all close rules live there; ledger event `closed`.
- Panel: rows labelled by task (release sessions by version), finished rows dimmed; detail actions `x` and `f` with y/n per session; unavailable actions say why.
- origin/main: fetched, no new commits, nothing to merge. Version stays 0.3.4; CHANGELOG untouched.
Next: owner checks it in the live panel, then push and PR.
Files touched: scripts/close.sh, bin/unigent, panel/model.ts, panel/register.tsx, panel/types/index.d.ts, panel/tests/{close,home,keys,render}.test.tsx, tests/e2e.sh, README.md, docs/spec.md, this task folder.
How to verify: `claude plugin test .`; `env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh` (about 4 min). Negative checks: "close: a working session is refused", "close: uncommitted worktree survives, session stops", "close: --finished closes only the two done, idle ones".
Not covered: not tried in a real running panel or against real sessions; `claude stop` and `claude agents` are stubbed in tests. That a stopped session leaves the `claude agents --json` list (so the row goes) is from this machine's list, where no stopped session appeared without `--all` (CLI 2.1.355).
Decisions:
- Owner addition relayed mid-task by the orchestrator: confirm every close, also one by one inside "Close finished". Read "delete" as close; nothing is deleted (open question in the result).
- "Finished" is the task's result.md (done or failed), not the CLI state: finished sessions often show as `blocked` here.
- Refused: working or busy, open prompt, registry paused or needs-input, result needs input or blocked, `blocked` with no result, and the current session while the registry still says working (`unigent status` updates it; a follow-up may be in flight). A current session whose last turn was not a result counts as waiting.
- An idle session with no result can be closed by name (`x`), never by "Close finished".
- Only `<project>-<task>-L<n>` sessions; the owner's own sessions are never closable.
- A project row with agents folds on Enter, so its detail is reached through the main session's row (or the Questions tab); "Close finished" sits there.
- In the shortest panes the "unavailable" reason is dropped before anything else; buttons and the prompt stay.
- Labels: slug minus filler words; two sessions with the same label get their start time.
- Also changed: the registry's needs-input no longer marks an older, finished session of the same project as waiting.
- `unigent close` from a terminal does not prompt; the confirmation is the panel's.
Open questions: separate confirmed delete of a closed session's worktree and branch (not built).
