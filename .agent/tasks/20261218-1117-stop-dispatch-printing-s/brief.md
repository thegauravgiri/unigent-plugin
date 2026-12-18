# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Stop dispatch printing "scripts/lib.sh: line 269: <home>/session-reuse: No such file or directory" when the optional setting files are absent.
Done when:
- Cause: in `reuse_enabled` and `reuse_idle_minutes` (scripts/lib.sh, about lines 269-271) the input redirect `< "$UNIGENT/session-reuse"` comes before `2>/dev/null`. Redirects apply left to right, so the shell reports the missing file before stderr is silenced. Fix both, for example by putting `2>/dev/null` first or reading with `cat ... 2>/dev/null`. Check scripts/ for the same pattern elsewhere and fix those too.
- Behaviour is unchanged: default on, and a default of 5 minutes when the files are absent.
- Add an e2e check that dispatch with neither file present prints nothing about them on stderr. Negative test: the check fails on the current code.
- Suite in a throwaway HOME: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` passes; `bash -n` on scripts passes.
- Work on a new branch from local main. Do not push.
Read first: CLAUDE.md; scripts/lib.sh
Tools: git, bash, the e2e suite
Helper: none
Fixes: none
Trial: none
Live change: no
Time check: the full e2e suite takes about 3 minutes
Out of bounds: the real unigent home; ~/.claude settings; pushing
Needs owner approval for: push
Final message: use the task result format
