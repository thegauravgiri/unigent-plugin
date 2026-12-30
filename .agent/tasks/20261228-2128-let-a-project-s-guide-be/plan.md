# Plan
Verified first: Claude Code 2.1.358 in a worktree under <repo>/.claude/worktrees/ loads the git-ignored CLAUDE.local.md of the repo root and of a workspace parent.
1. lib.sh has_rules and a Python twin in paths.py (discover, hook): accept CLAUDE.local.md; a file holding only unigent's group import does not count.
2. dispatch: `--bootstrap --local` (automatic with Records local); exclude the file; name the file in the prompt when it is the only guide.
3. Local bootstrap: the session writes it in its worktree; the hook copies it to the project root (never over the owner's text). Project stays dormant until --activate.
4. Docs (spec, README, orchestrator rules), e2e checks, full suite.
