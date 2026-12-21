# Plan
1. dispatch.sh: read brief `Checks:` line (light|full, default full; template placeholder/unknown -> full, unknown real value refused). light adds a CHECKS_RULE to the prompt; full adds nothing (prompt byte-identical to today). Ledger tag checks=light.
2. reply.sh: optional `--checks light|full`; light appends a line to the relayed message (resume and live paths). Absent = message unchanged.
3. templates: task-brief.md line, orchestrator.md guidance, commands/reply.md.
4. tests/e2e.sh: negative (default prompt unchanged, no "light" text), light prompt, bad value refused, reply paths.
5. README, docs/spec.md, CHANGELOG (Unreleased).
