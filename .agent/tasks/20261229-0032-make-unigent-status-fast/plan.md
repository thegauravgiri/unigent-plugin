# Plan
1. scripts/status.py: refresh + print in one Python process (imports reg, hook, autoresume, usage, livechg).
   status.sh keeps the claude calls, pid checks, auto-resume launches and housekeeping jobs (bash: Windows pids, bash on PATH).
   With UNIGENT_STATUS_WAIT>0 it prints in a second process after the wait, so the table reflects what the jobs did.
2. One git call per project for the task home (cache in hook.py); `date` instead of Python for clock times.
3. e2e part 96-status-speed.sh: 16 projects, ~38 open sessions, ~200 tasks; counts Python starts; negative display checks.
4. Compare old and new output and state byte for byte on copies of the same fixture; time both.
5. docs/spec.md, CHANGELOG (Unreleased), e2e, typecheck.
Work in a scratch clone ($CLAUDE_JOB_DIR/tmp/clone); fast-forward this worktree once, at the end.
