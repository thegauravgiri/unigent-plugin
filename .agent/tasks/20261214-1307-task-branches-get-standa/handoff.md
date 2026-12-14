# Handoff
Goal: Standard task branch names with cleanup keyed to recorded branches.
Done: dispatch prompt rename + branch.txt; hook syncs/fills branch.txt; cleanup uses records (+legacy worktree-*, shared names excluded); push falls back to branch.txt; docs, changelog, 0.2.4; 10 new tests.
Next: owner review/merge; optional push.
Files touched: see result.md.
How to verify: run tests/e2e.sh with a throwaway HOME (61 pass); negative cases are the "(c)" checks.
Decisions: branch.txt lives beside worktree.txt in the task home; hook fills it from the worktree HEAD only if absent; version bumped to 0.2.4 as the brief asked, no tag.
Open questions: none blocking.
