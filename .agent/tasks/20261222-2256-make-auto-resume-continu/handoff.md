# Handoff
Goal: Make auto-resume continue a task session whose turn ended because the computer slept, like other network errors.
Done:
- Reproduced from transcripts and job timelines (a66dd344 at 22:22, 147abdd7 "Connection lost" at 19:51). Three causes:
  1. API errors run StopFailure, not Stop; unigent had no StopFailure hook, so neither ending started a retry. The transcripts show no Stop hook run for them.
  2. The sleep text matched no transient pattern (the old classifier exits 1 on it). "Connection lost" did match, so cause 1 alone lost the 19:51 one.
  3. The errored session is listed as "blocked", which the retry worker read as "working" and would have skipped.
- StopFailure wired to log-turn: transient starts a retry; anything else sets Status=failed, ledger `turn-failed`, one notice.
- One list in autoresume.py; the cut-off family counts only on messages starting "API Error".
- The retry time is a wall-clock slot in .unigent/autoresume/<project>.due, polled every 15s; status restarts a lost worker.
- Give-up, auto-resume turned off mid-wait and "result written" no longer leave Status=working.
Next: release; on the first real API error check for an `auto-resume` ledger row.
Files touched: see result.md.
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`; the checks after "an API error ends a turn with StopFailure" include the negatives.
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- A late slot is judged against the time budget at the time it was due, and the first retry after a sleep ignores the budget: the wall clock runs during sleep, so a long sleep would otherwise always end in give-up. Usage mode red/freeze and the attempt limit still apply.
- With auto-resume off, an API error now shows `failed` (the brief: never "working" with nothing running). The owner's setting was not changed.
- A blocked session is retried only when its transcript ends on an API error, so permission prompts are left alone.
Not verified against a real Claude Code (stub only): that StopFailure fires as documented for the sleep case, and what `claude agents --json` lists for an errored session ("blocked" comes from the job timeline).
Limits: the watchdog still counts wall clock, so a session still "working" on wake past its budget is stopped as before. After a restart the missed slot runs only when something calls `status`.
Open questions:
- none
