# Plan
1. scripts/livechg.py: `scan` (merged task branches -> merged.txt, ledger "merged", after-merge hook once), `list` (merged live changes not confirmed + build status per host via gh/az/glab), `confirm <task>`.
   status.sh runs scan before cleanup, then list. cleanup.sh scans first too (it deletes merged branches).
   Hook: $UNIGENT/hooks/after-merge <task> <project> <branch> <pr-id> <result.md>; none ships. pr.sh writes pr.txt.
2. scripts/lessons.py: inbox -> dedupe -> group by project/group -> proposals under knowledge/proposals/; marks items [x]. Grouped projects stay in their group.
3. scripts/report.py: ledger + inbox only. `unigent report [--since]`.
4. Short reports: templates, orchestrator rules, dispatch prompt; check parsers (questions.py, pr.py, hook.py) with short fields.
5. Templates ask the deploy question. README/spec/CHANGELOG(Unreleased)/orchestrator docs. e2e checks incl. negative (old code).
