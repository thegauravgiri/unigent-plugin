# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Let the orchestrator pass facts it has verified along with the owner's verbatim reply, so a task session does not keep acting on stale findings.
Problem seen in real use: a task session asked the owner "draft messages to request X, Y, Z", but the orchestrator had already verified X, Y, Z were done. The orchestrator rules say "answer only with the owner's own words", so the session never got the verified facts, kept asking about done items for several turns, and the owner had to tell the orchestrator to pass the context. The owner's words must stay verbatim and separate; verified facts are not answers given on the owner's behalf.
Done when:
- `unigent reply <project> "<owner words>" [--context "<facts>" | --context-file F]` builds the message as two clearly separated parts: "Reply from the owner (relayed by the orchestrator): <words verbatim>" then "Context checked by the orchestrator (facts, not the owner's decision): <facts>". Works for both paths (live session via SendMessage text it prints, and resume). Without --context the message is exactly as today (upgrade test).
- The context is recorded in the task's record (ledger or the task folder) next to the reply, so later readers can tell owner words from orchestrator facts.
- Orchestrator instructions (templates/orchestrator.md and docs/spec.md, "Questions from task sessions"): the owner's answer stays verbatim and is never invented; when the orchestrator has verified facts that bear on the question (e.g. a question offers options that are already done, or it relies on findings the orchestrator has since re-checked), it adds them with --context, stating what was checked and how. It must not use --context to choose an option for the owner. Also: when the owner's reply is "yes" to a suggestion the orchestrator wrote, include that suggestion's text in --context so the session knows what "yes" refers to.
- Task-session side (the task template / session rules): before asking the owner to request or do something, re-check stale findings when a cheap read-only check exists; treat orchestrator context as facts to verify or use, not as owner decisions.
- Negative test: an e2e check that a reply with --context containing the word "approve" does not appear in the owner part and that the owner part is byte-identical to the input; and that a reply without --context is unchanged from before.
- Tests pass (count before and after reported), syntax checks pass.
Context: plugin runs from this local checkout; main is 1 commit ahead of origin (stderr fix), build on top of it. Relevant code: scripts for `reply` (bin/unigent, scripts/reply*.sh or similar), templates/orchestrator.md, docs/spec.md, CHANGELOG.md, tests/e2e.sh.
Principles for every unigent change (the plugin serves any user, not one owner):
- Detect, don't assume. Defaults keep today's behaviour; changes are opt-in. Existing homes upgrade cleanly (an upgrade test proves it).
- Personal or client steps go through documented extension points in the owner's home, never into plugin code. No client names, hosts or org names in code, docs or tests.
- No secrets by default.
- Respect each user's own settings: commit attribution follows the user's Claude Code settings; the plugin adds none.
- Tests run only in a throwaway HOME: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`. Add `check` lines for each feature. Syntax checks: `bash -n scripts/*.sh scripts/hooks/*.sh bin/unigent tests/e2e.sh` and `python3 -m py_compile scripts/*.py scripts/hooks/*.py`.
- Update README, docs/spec.md, the orchestrator instructions (templates) and CHANGELOG for every user-visible change, with neutral examples.
- Short reports: result.md in the 5-line format.
Read first: the project's CLAUDE.md, docs/spec.md ("Questions from task sessions"), templates/orchestrator.md.
Tools: bash, python3, the e2e suite.
Helper: none, because it is a contained change with its own tests.
Fixes: none
Trial: none
Live change: no
Time check: the e2e suite; time one run first.
Out of bounds: no push; do not edit the owner's home (/Users/gauravgiri/uhome) — the owner's CLAUDE.md is updated by copying the new template only if the owner asks.
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format.
