Goal: Write CLAUDE.md for unigent-plugin.
Done: Read README, manifests, scripts, hooks, tests; verified commands; wrote CLAUDE.md.
Next: Owner reviews; optionally fix README's "40 checks" (now 51).
Files touched: CLAUDE.md, .agent/tasks/20261214-1306-bootstrap-claude-md/*
How to verify: wc -l CLAUDE.md (<150); negative test: grep -nE 'AKIA|sk-|ghp_|xox|password|token|@[a-z]+\.|https?://' CLAUDE.md returns nothing; run e2e in a throwaway HOME.
Decisions: Documented e2e command with env -i/mktemp HOME because the suite writes to $HOME. No linter exists, so listed syntax checks only.
Open questions: none
