# Handoff
Goal: Fix `unigent status` hanging and the watchdog stopping a working session without a result.
Done:
- status: merge check and cleanup run as detached jobs (scripts/housekeeping.sh), status waits up to 5 s; fetches run in parallel with a 10 s limit; build lookups run in parallel with a 4 s limit; every skip is printed.
- cleanup: fetch now comes before the merge check; a task being dispatched (`launching` marker) is left alone; two scans cannot both run the after-merge hook.
- watchdog: waits while a subagent transcript changed in the last 15 min (ledger `watchdog-wait`); before a stop keeps this turn's result.md or writes an interim one; status and auto-resume look past the interim one.
- Negative tests in tests/e2e.sh, README and docs/spec.md updated.
Next: owner review, merge, release (version and CHANGELOG unchanged).
Files touched: see result.md.
How to verify:
- `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` (about 7 min; the "reliability" block holds the slow fetch, CI and hook cases, the live subagent and the interim result).
- `claude plugin test .`
Timings (throwaway home: 10 projects, each fetch stalling, 3 unconfirmed live changes with a stalled `gh`):
- before: 291 s, on both of two runs
- after: 10 s and 9 s, printing "cleanup is still running" and "build: skipped (gh took over 4s)"
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- Status hang cause: inferred, not observed. `status` was not run in the owner's home (it rewrites the registry and removes sessions). There, `git ls-remote` on this repo took 3.7 s, a `gh run list` 0.9 s and `claude agents` 0.1 s; the old code fetched each registered project in turn and asked CI once per live change in turn, with no fetch limit. Which step passed 120 s on 22 Dec is unknown. The transcript scans were cheap (under 0.1 s for one scan).
- Watchdog cause: the 18:35 stop was exactly the 90 min budget (dispatched 17:05). File times show a subagent running 17:10-18:35; only the lead's transcript was checked, so it read as idle. Transcript contents were not read.
- No ceiling on the subagent wait, because the brief says such a lead is not stopped. A looping subagent would run until it stops or the owner stops it.
- "Working" means a subagent transcript written in the last 15 min (UNIGENT_WATCHDOG_SUBAGENT_MIN), longer than the longest single tool call.
- The interim result holds task file names, branch and change counts only, nothing from the conversation, so no secret can leak into it. An earlier turn's result is moved to result-previous.md.
- Behaviour change: cleanup lines may now appear on a later status. With 10 test projects and no network delay cleanup alone took about 4 s, so "cleanup is still running" is likely to show often on a machine with many projects. UNIGENT_STATUS_WAIT raises the wait.
- This task was itself stopped at 22:02 by the installed (old) watchdog for passing its 30 min budget; the follow-up committed the work first.
Open questions:
- Hard ceiling on the subagent wait: yes or no.
