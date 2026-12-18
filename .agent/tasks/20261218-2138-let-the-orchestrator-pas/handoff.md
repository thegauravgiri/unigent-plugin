# Handoff
- reply.sh parses --context / --context-file anywhere in the args; blank context is treated as none, so the message stays byte-identical to before.
- Live path prints the owner line unchanged, then (only with context) a blank line and the context line, to be sent in the same message.
- Record: `<task folder>/replies.md` (owner verbatim, context apart; token-looking values masked) written when the message is built, so on the live path it exists before `--sent`. Ledger row on resume notes "with orchestrator context"; counts only, no content.
- Spec had no "Questions from task sessions" section (that text lives in templates/orchestrator.md), so I added one to docs/spec.md.
- Task-session rules live in the dispatch.sh prompt (rule 6b); added the re-check and "context is facts, not decisions" wording.
- Merge of origin/main: fetched, nothing new to merge.
- Note: CLAUDE.md says 131 checks; the suite is now 319. Not edited (outside brief).
- Not done: version bump (release-only).
