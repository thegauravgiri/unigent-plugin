# Task result
Status: done
Summary: All seven token-saving changes are on dev and live in this dev-mode checkout: a task session now starts at 57.1k tokens at L1 (was 60.2k) and 60.0k at L2 (was 63.1k), and orchestrator.md is 23,812 bytes (was 28,642). The next session start here adds `autoCompactWindow: 150000` to your home settings, since the key is new there.
Evidence: e2e 669 passed, 0 failed; panel tests 122 passed; origin/main was fetched and is already in dev (nothing to merge).
Files changed: scripts/{lib.sh,result.py,tokens.py,report.py,questions.py,sync_home.py,dispatch.sh,reply.sh,autoresume.sh}, bin/unigent, templates/{orchestrator.md,orchestrator-procedures.md,home/settings.json}, tests/e2e/95-tokens.sh, docs/spec.md, README.md, CHANGELOG.md
Branch: dev
Verify: `unigent report --tokens --since 2026-12-13` and `unigent result unigent-plugin` - costs per role at list prices, and this result in short form
Open questions: none
Next step: restart the orchestrator so it picks up the new rules and compact window, then compare `unigent report --tokens` after a few days.
Lesson candidate: `disableBundledSkills`, or turning off `workflow-authoring`, costs more context than it saves (Claude Code 2.1.358); measure with `/context` before trusting a token-saving setting.
