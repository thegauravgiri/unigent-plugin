# Plan
Edit in a scratch clone ($CLAUDE_JOB_DIR/tmp/clone), e2e with temp HOME, then fast-forward the shared worktree once.
1. home settings.json autoCompactWindow 150000; sync_home adds only when the key is missing.
2. session_args: autoCompactWindow 250000, bashOutputMaxChars 12000 (confirmed on claude --bg 2.1.358).
3. scripts/result.py + `unigent result <project> [task]`; allow rule; used in the Report step.
4. orchestrator.md: new rules, Compact instructions; rare procedures to templates/orchestrator-procedures.md.
5. questions.py --hook silent without NEW items.
6. session_args: disableBundledSkills; a brief that names a bundled skill gets skillOverrides for the rest instead.
7. `unigent report --tokens [--since]`: transcript usage counters, dated price table.
Checks: tests/e2e/95-tokens.sh; spec, README, CHANGELOG. Then unigent:verifier (diff).
