# Plan
Root cause (from transcripts and job timelines):
1. API errors fire StopFailure, not Stop; unigent registers no StopFailure hook (19:51 and 22:22 ran no hook).
2. "went to sleep mid-response" is not in the transient list.
3. After an API error Claude Code lists the session as "blocked"; the worker treats that as working and never retries.
Changes:
- hooks.json + hook.py: handle StopFailure (retry, or Status=failed with a `turn-failed` row).
- autoresume.py: pattern lists in one place, incl. the cut-off family on "API Error" messages.
- autoresume.sh: wall-clock due file, polled; late slot runs once; budget judged at the slot; no ghost "working".
- status.sh: restart a lost worker from the due file; scan blocked sessions; set failed.
- e2e negatives, README, spec, orchestrator rules.
