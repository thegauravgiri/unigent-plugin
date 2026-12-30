# Handoff
Goal: make `unigent status` fast on a real home (16 projects, ~38 open sessions, 200 tasks).
Done:
- `scripts/status.py`: refresh and print in one process. `status.sh` keeps the claude calls, pid checks, auto-resume launches and housekeeping jobs.
- One git call per project for task homes (`hook.common_dir`, cached); `date` replaces Python for job times.
- e2e part `96-status-speed.sh` (+ `big-home.sh`): 1 Python start per status (2 with `UNIGENT_STATUS_WAIT`), display checks for waiting, paused, failed, multi-session, and a non-list listing.
- docs/spec.md and CHANGELOG (Unreleased). No release.
- origin/main was already contained in dev (merge: already up to date), so no rerun was needed after it.
Next:
- Release only when the owner asks.
Files touched: see the commit "Start Python once per unigent status (status-speed)".
How to verify:
- `env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh`
- Negative: `UNIGENT_PLUGIN=<checkout before this commit> bash tests/e2e.sh 96-status-speed` fails the three "speed:" checks.
Measurements (fixture, this Mac, bash 3.2, stub claude): 4.25-4.43 s before, 0.63-0.65 s after. The owner's 6.2-6.6 s is higher than the old fixture time; real `claude agents --json` takes about 0.1 s per call (two calls), and the stub takes less. Not measured on the real home (out of bounds).
Decisions:
- With `UNIGENT_STATUS_WAIT` set (tests; default unset) printing runs in a second process after the wait, so the table still shows what the jobs changed.
- Bash keeps what needs bash on Git Bash: MSYS pid checks, `bash` launches.
- The `running:` listing is now read at the start of the call, not after the housekeeping step.
- The claude calls, `normalize` and `task_sessions` rules stay in lib.sh; status.py mirrors the two rules (lib.sh is still used by dispatch).
- Not tested on Linux or Git Bash. Known small differences there: Python's lines end LF on Windows; the table pads non-ASCII names by bytes (gawk pads by characters); a summary cut mid-character by GNU cut's byte rule now drops that character.
- Not run by a separate verifier (level L1, work alone).
- The comparison's one difference across runs was timing only (a 60 s auto-resume retry firing, and a background cleanup finishing before or after the next status); it disappeared with a long retry delay and a longer pause.
Open questions: none
