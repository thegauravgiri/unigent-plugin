# Handoff
Goal: Resume a task session automatically after a transient API/network error, with backoff, limits and an off switch.
Done: feature/light-checks fast-forwarded in first (stacked fix); scripts/autoresume.py (classifier, settings, ledger counts), scripts/autoresume.sh (detached worker: backoff, guards, resume with a labelled note, ledger rows, give-up with Status=failed and one notification), hook.py (Stop starts the worker; notify no longer marks such a turn as waiting while the feature is on), status.sh (fallback: reads the transcript's last turn; keeps working status while a worker waits), `unigent autoresume` entry; docs, orchestrator rules, changelog; 16 checks. origin/main merged: already up to date.
Next: rerun the whole suite once after the last classifier tweak; merge.
Files touched: see result.md.
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (about 8 min). Negative checks: `auto-resume: off` keeps needs-input on an error turn; a plain question, a long answer that mentions a network error, and a done result are unchanged with the default on. Count: 369 checks before (the suite used to stop silently at one `exit 0` inside a check; fixed by a subshell), 385 after.
Decisions:
- Default on, as the brief asks; off by `off` in `auto-resume`. Attempt limit = number of entries in `auto-resume-delays` (default 1 3 10, max 5).
- Only short messages (800 chars or less) count as an error turn, so a long answer that mentions a network term is not retried. Cost: an unusually long error text would be missed.
- "Budget spent" = minutes since the task's latest start row (dispatched, replied, followup, auto-resume) reaching the level's budget, or usage mode red/freeze; then a skip row, Status failed, one notice.
- Resume stops the finished-turn process first (avoids a forked copy), then `claude --resume --bg` like reply.sh.
- Give-up uses the existing Status `failed`.
- The 15 Dec-21 Dec real-world error wording is not known; the regex covers the listed cases (ENOTFOUND, ECONNRESET, response stopped arriving, 5xx, overloaded). Extend `TRANSIENT` in autoresume.py if a real message slips through.
Open questions: none
