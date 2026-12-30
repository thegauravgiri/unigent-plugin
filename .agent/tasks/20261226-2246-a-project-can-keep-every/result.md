# Task result
Status: done
Summary: `unigent reg set <project> Records local` now keeps task records out of git, and `commit` (default) prompts and settings are unchanged. Owner accepted one departure from the brief: local-mode sessions write to the ignored `.agent/tasks/<id>/` in the worktree and unigent copies it to the task home, because file tools cannot write there from a worktree.
Evidence: tests/e2e.sh 555 passed, 0 failed; panel tests 122/0; typecheck and syntax checks pass.
Files changed: scripts/{reg.py,lib.sh,dispatch.sh,onboard.sh,cleanup.sh}, scripts/hooks/{guard.py,hook.py}, tests/e2e.sh, docs/spec.md, templates/orchestrator.md, README.md
Branch: dev
Open questions: the committed brief copy (this and some earlier tasks) names a real team project; remove the name before releasing dev into the public main?
Next step: decide on the project name, then release dev when you want the setting live; nothing was pushed or released (origin/main merged: already up to date).
Lesson candidate: A worktree-isolated session's Write/Edit tools refuse paths under the main checkout's .git, so do not design task output to be written there directly.
