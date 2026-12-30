# Handoff
Goal: propose a lightweight proof-of-output habit for unigent task sessions (plan only).
Done:
- Proposal (docs/proposals/proof-of-output.md), plan review (critique.md).
- Built after the owner's "build unigent" (relayed 12:06): scripts/proof.py, dispatch/pr/sync/cleanup/guard changes, Proof: and Verify:, Preview setting, rules, docs, 34 e2e checks.
Next:
- Try one real task with visible output and one real `unigent pr` per host; upload paths have only run against stubs.
- Release (CHANGELOG, version) only when the owner asks.
- Panel does not show Verify: yet.
Files touched: see `git log --stat` from 03c2c1d.
How to verify:
- env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh   (checks named "proof:"; 589 passed, baseline 555)
- Negative test: "proof: negative: a backend-only task (no capture) gets no comment and no upload".
Decisions:
- The restarted session's brief still said plan only; it is the original brief, and the owner's "build unigent" came after it.
- No diff verifier on the code: the task allows one helper and it was spent on the plan review.
- Comment carries GIFs only, the PDF stays local; a screenshots-only change gets a slideshow GIF (our reading of "we put gif").
- Defaults taken for the unanswered questions: on by default; the pr dry run is the look before upload; public repos get names only unless the brief asks by name; our own older comment is replaced; local capture files are kept; no separate `proof` posting command; after shots only.
- Azure binary upload uses urllib with the PAT or the az token held in memory, redirects off; threads go through az devops invoke.
- Two existing records checks were narrowed to the exact `.agent/` exclude line, because the new capture line also contains it.
- The committed brief copies have the team project name and PR numbers replaced.
- CLAUDE.md still says 131 checks and v0.2.3; not changed.
- Dev mode is on for this machine and points at this worktree, so the new code was already live while uncommitted (the 12:50 dispatch of this task used it) and stays live without a release.
Open questions: section 5 of the proposal (defaults above stand unless changed).
