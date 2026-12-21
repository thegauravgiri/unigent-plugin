# Handoff
- Stack branch `feature/worktree-setup-and-test-baseline` did not exist locally, so the ff-merge was skipped; the base already contains the earlier work (origin/main ancestor check passed).
- Parsing: `Checks:` missing, empty, the template placeholder (contains `|` or starts with `<`) = full. `light` or `full` (prefix, so "light, because ..." works) accepted. Anything else refuses dispatch, so a typo can't silently pick the wrong depth.
- Light adds one sentence to prompt item 2 (and to the live follow-up message); full adds nothing. Ledger tag `checks=light`. Dry-run prints a `checks: light` line.
- reply: `--checks light|full`; light adds a paragraph to the resume message and to the live-path print; ledger replied detail gets "(checks light)". Absent = byte-identical message.
- Orchestrator rule: light for copy/time/number swaps and single-asset additions; Live change: yes and high-risk work stay full.
- Tests: the real dispatches in the new block back up and restore ledger/registry, otherwise the later daily-cap check fails. CLAUDE.md's "131 checks" is stale (suite had 319 passing before); not changed since CLAUDE.md is outside scope.
- Version and release not touched; CHANGELOG entry is under Unreleased.
