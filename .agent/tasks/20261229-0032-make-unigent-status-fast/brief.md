# Task brief
Project: unigent-plugin
Goal: Make `unigent status` fast on a real home. The 28 Dec fix measured 0.7 s on a fixture, but the owner's home (16 projects, about 38 open sessions, 200 tasks) takes 6.2 to 6.6 s. A trace shows no single slow step: it starts Python once or more per project and session. Read everything in one Python process per status call, and make the fixture match a real home's number of sessions and tasks so the test shows the problem.
How to work: this worktree is the live plugin. Edit and test in a scratch clone with a temporary HOME and UNIGENT_HOME, then bring finished commits over in one step.
Done when:
- status takes under 1.5 s on a fixture of that size, with byte-for-byte the same output as before for the same state (negative test: waiting, paused, failed and multi-session projects still show correctly).
- An e2e check guards the number of Python starts, not the time, so it does not fail on a busy machine.
- The whole e2e suite passes; docs/spec.md and CHANGELOG.md updated; no release.
Read first: CLAUDE.md, docs/spec.md
Helper: none
Fixes: 20261228-2317-fix-the-reliability-bugs
Trial: none
Proof: none
Live change: no
Time check: tests/e2e.sh (188 s)
Out of bounds: the owner's home folder; no push, no release; no AI attribution
Needs owner approval for: push, deploy, delete, release
Final message: use the task result format
