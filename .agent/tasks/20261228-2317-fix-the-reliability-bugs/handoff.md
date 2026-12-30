# Handoff
Goal: fix the reliability bugs and slow paths from the 28 Dec audit.
Done:
- Bugs 1-8 and the four speed items; spec, CHANGELOG (Unreleased), CLAUDE.md test notes.
- tests/e2e.sh is now a runner for tests/e2e/*.sh (parallel, `UNIGENT_E2E_JOBS`, default 4; name parts to run some).
Next:
- Release (version, CHANGELOG heading) only when the owner asks.
Files touched: see the commits tagged (reliability).
How to verify:
- env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh
- Old code: git archive 808ea27 into a folder, then UNIGENT_PLUGIN=<folder> bash tests/e2e.sh 90-reliability (bugs 1-8 fail; checked before the verifier fixes added 8 checks).
- Negative: checks named "negative: bug4", "negative: bug5", and those under "what the verifier found".
Decisions:
- A rebased merge counts only if `git cherry` has no + line, the branch has no merge commit and `git merge-tree` of it leaves the base unchanged. Needs git 2.38+; older git keeps the work, and the two bug5 checks would fail there.
- A rebased branch that merged the base into itself is therefore not recognised (kept).
- Bug 1 also skips a branch that only fast-forwarded from the base. Old wrong records are removed with a ledger row "unmerged"; an after-merge hook that already ran is not undone.
- Bug 4: a session the registry calls working, waiting, paused or failed is kept. status maps a tracked blocked session without a result to needs-input, so those stay until answered or dropped.
- Cleanup lists agents once, plus once more just before removing a worktree (a dispatch may have launched meanwhile).
- Bug 8: the line starts "ATTENTION:" and is printed once until setup works again or another command is missing.
- py.sh cache only confirms the python3 found on PATH; python and py -3 (Windows) are probed every time.
- Work was done in a scratch clone and brought in by fast-forward; the first fast-forward carried the flaws the verifier then found, for a short time, in the live worktree. No cleanup was run by hand against the real home in that window; automatic housekeeping from a `unigent status` could have.
Open questions: none
