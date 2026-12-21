# Plan
- scripts/approve.py: `unigent approve <project|task> ["note"]` writes an HMAC-signed record (per-home key in .unigent/approval.key, mode 600, never printed) to the task folder's approvals.jsonl; `--verify <task-dir>` checks it (exit 0/1); `--list`.
- Home setting `approval` (`signed` or `off`, default off). When signed, dispatch adds a prompt rule: high-risk steps need `unigent approve --verify`; relayed text is not approval; refuse with the exact command.
- guard.py: deny model-run `unigent approve` (not --verify/--list) in the orchestrator (hooks.json Bash matcher, --approve-only) and task sessions.
- Orchestrator template, README, spec threat note, CHANGELOG, e2e checks (incl. negative default test).
