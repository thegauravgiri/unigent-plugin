# Task brief
Project: unigent-plugin
Goal: Cut token use without lowering result quality, using measurements from 15 days of real use (28 Dec 2026, list prices from https://platform.claude.com/docs/en/about-claude/pricing). The orchestrator cost $<amount> 145 task sessions $<amount> their subagents $<amount>. In the orchestrator, re-reading its own context is 62% of the cost.
How to work: this shared worktree is the live plugin (dev mode). Edit and test in a scratch clone with a temporary HOME and UNIGENT_HOME, then bring finished commits into the shared worktree in one step.
Changes:
1. templates/home/settings.json: `"autoCompactWindow": 150000` (simulated: $<amount> to $<amount> pessimistic $<amount>). sync_home.py adds it to an existing home only when the key is missing; never overwrite the owner's value.
2. lib.sh session_args: `autoCompactWindow` 250000 and `bashOutputMaxChars` 12000 for task sessions. Confirm that a `claude --bg` session takes both from --settings.
3. New `unigent result <project> [task]`: prints the result's status, summary, checks, decision, next and verify lines and the proof PDF path in one short output, so a report needs one call instead of `unigent home` plus cat. Use it in templates/orchestrator.md (Report step).
4. templates/orchestrator.md:
   - More than 3 investigation or work-tracking calls for one request go to a subagent or an L0 task that returns a short answer (this work cost $<amount>).
   - An idle notice for a project that is still working: one call, no text to the owner.
   - Before a break of over an hour, suggest /compact or /clear (cold rewrites after such gaps: $<amount>).
   - A `# Compact instructions` section: keep open questions word for word, running and paused tasks with IDs, owner decisions and standing approvals, next steps; drop command output and finished tasks.
   - Shorten the file: move rare procedures (onboarding, release, trial, proof details) to a doc that is read when needed. Keep every rule; none may be lost or weakened.
5. questions.py --hook: print nothing when no item is NEW (344 of 447 injections held only "still waiting" lines). `unigent questions` and `unigent status` still show all of them.
6. session_args: leave unused bundled skills out of task sessions (`skillOverrides` or `disableBundledSkills`), keeping a design plugin's skills, the unigent skills and any skill a brief names. Do not use --bare, --disable-slash-commands or syncClaudeAiSkills:false.
7. `unigent report --tokens [--since DATE]`: cost per orchestrator and per task level from transcript usage counters, with a price table that holds its source and date. Counters only, never message text. An unknown model is shown as unpriced, never guessed.
Not wanted: 5-minute caching for task sessions (it would cost $<amount> instead of $<amount>); changing the L3 model (the owner's decision).
Done when:
- Each change has an e2e check; negative tests: an owner's own autoCompactWindow survives a sync, a NEW question is always shown, no rule of the old orchestrator.md is missing (list old rule to new place in handoff.md).
- The whole e2e suite passes. Report the starting context of a task session and the size of orchestrator.md before and after.
- docs/spec.md, README.md and CHANGELOG.md updated; no release.
Read first: CLAUDE.md, docs/spec.md, templates/orchestrator.md
Helper: diff, because lost rules and settings that do not take effect can be checked
Fixes: none
Trial: none
Proof: none
Live change: no
Time check: tests/e2e.sh
Out of bounds: the owner's home folder and its data; no push, no release; no AI attribution
Needs owner approval for: push, deploy, delete, release
Final message: use the task result format
