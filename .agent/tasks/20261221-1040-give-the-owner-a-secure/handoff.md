# Handoff
Goal: let the owner approve a high-risk step from their own terminal so sessions need not trust relayed text.
Done: approve.py (approve, --verify, --list); per-home key `.unigent/approval.key` (600, never printed); records in task folder `approvals.jsonl`; home setting `approval` (signed|off, default off); dispatch rule 9 only when signed; guard denies model-run `unigent approve`, approve.py and key reads (task sessions via guard.sh, orchestrator via a new `--approve-only` PreToolUse hook); orchestrator rules, README, spec threat note, CHANGELOG; 13 e2e checks.
Next: optionally make approval single-use or time-limited; the owner decides.
Files touched: see result.md.
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (about 5 min), then `== 414 passed, 0 failed`. Negative test: "approval: default (no file) leaves the prompt as today".
Decisions: off by default (today's behaviour). Command-level guard rather than a TTY check, because the owner's `!` prefix is not reliably a TTY. Record is valid for the whole task; the note says what was approved. The spec's threat note states the limits: same-OS-user processes can read the key, the session rule is prose, the guard is best-effort.
Open questions: none
