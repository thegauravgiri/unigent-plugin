# Task result
Status: done
Summary: A git-ignored CLAUDE.local.md now counts as a project's rules (activate, dispatch, discover, status), and `--bootstrap --local` (automatic with Records local) writes one that is never committed. Fetched and merged origin/main (already up to date); not pushed.
Evidence: full e2e 604 passed, 0 failed (15 new "local guide:" checks); real Claude Code 2.1.358 in a nested worktree read the root's and the workspace parent's CLAUDE.local.md.
Files changed: scripts/{lib.sh,dispatch.sh,onboard.sh,status.sh,discover.py,paths.py,hooks/hook.py}, bin/unigent, templates/orchestrator.md, docs/spec.md, README.md, tests/e2e.sh, .agent/tasks/20261228-2128-let-a-project-s-guide-be/
Branch: dev
Open questions: none
Next step: release dev into main when you want it, then `unigent onboard --activate <project>` for the project that keeps CLAUDE.local.md.
Lesson candidate: Run long suites with time to spare for the watchdog; debug one section standalone instead of rerunning all of e2e.sh.
