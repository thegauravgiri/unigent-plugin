# Plan
- scripts/autoresume.py: classify a turn's text as a transient API/network error, read settings (home files `auto-resume`, `auto-resume-delays`), count attempts from ledger.
- scripts/autoresume.sh <project> <session>: detached worker. Gives up (ledger `auto-resume-gave-up`, Status=failed, one notification) after the last attempt; else sleeps the backoff, re-checks guards (same session, not paused/needs-input/stopped, no result, not working, budget and usage mode ok), resumes with a labelled note, records `auto-resume`, starts a watchdog.
- hook.py: Stop on a non-result error turn spawns the worker (log-turn); notify/waiting skip needs-input for such a turn while the feature is on.
- status.sh: a session that ended without a result whose transcript tail is a transient error starts the worker too.
- tests/e2e.sh: negative (off, normal question, result) + new checks. Docs: README, spec, orchestrator, CHANGELOG.
