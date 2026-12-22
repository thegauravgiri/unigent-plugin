# Task result
Status: done
Summary: Each user can now keep preferences in `prefs.md` in their unigent home (`unigent prefs`), and `push`/`pr` select or check the preferred git-host account, pushing nothing when they cannot. Over SSH the key still decides which account pushes; the command says so but cannot enforce it.
Evidence: e2e 500 passed, 0 failed; typecheck ok; `claude plugin test .` 104 pass; origin/main merged (already up to date).
Files changed: scripts/prefs.py (new), scripts/lib.sh, scripts/push.sh, scripts/pr.sh, bin/unigent, templates/orchestrator.md, templates/home/settings.json, commands/push.md, commands/pr.md, README.md, docs/spec.md, tests/e2e.sh
Branch: dev
Open questions: none
Next step: Record your accounts with `unigent prefs set gh-account owner=<owner> <account>` once this version runs; release when wanted (not pushed; CHANGELOG and version untouched).
