# Handoff
Goal: cut token use without lowering result quality (brief of 28 Dec).
Done:
- Changes 1 to 7 of the brief, each with checks in tests/e2e/95-tokens.sh; spec "Token use", README, CHANGELOG (Unreleased). No release.
- unigent:verifier (diff) found a `unigent result` parsing bug, a dispatch-time rule moved out of reach, the compact heading mid-file, and two minor gaps; all fixed with checks. The fixes were not sent back to the verifier.
Next:
- Release only when the owner asks.
Files touched: see the commits tagged (token-use).
How to verify:
- `bin/unigent typecheck`, then `env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh`
- Negative: checks "negative: an owner's own window survives a sync", "negative: a NEW question is always shown", "negative: no rule was lost".
Measurements (`/context` on real `claude --bg` sessions, sonnet, real session_args):
| | before | after |
| --- | --- | --- |
| L1 start | 60.2k of 1M | 57.1k of 250k |
| L2 start | 63.1k | 60.0k |
| Skill listing | 6.8k | 3.7k |
| orchestrator.md | 28,642 bytes | 23,812 bytes (+ procedures, read on demand) |
- Settings confirmed on `claude --bg` 2.1.358: the window shows as 250k; 19.5KB of command output was cut and saved to a file. A project settings.json with 150000 shows as 150k (checked with `claude -p`).
- `report --tokens` since 13 Dec: total $<amount> orchestrator $<amount> with subagents (brief: $<amount>), task sessions $<amount> (brief: $<amount>), task subagents $<amount> (brief: $<amount>). On four sessions it matched Claude Code's own recorded cost to within about 10%, slightly lower. I could not explain the task-session gap; the brief's window or method may differ.
- The savings simulated in the brief were not re-run here.
Old rule -> new place (line numbers of the old templates/orchestrator.md; lines not listed are unchanged in orchestrator.md). "P:" is templates/orchestrator-procedures.md, moved word for word; each has a pointer in orchestrator.md.
| Old line | Rule | New place |
| --- | --- | --- |
| 20, 21 | dormant projects, sandbox | P: Dormant projects; main keeps "never dispatch ordinary work to it" |
| 22 | one repo per project, workspaces | P: Workspaces; main keeps "never dispatch to a workspace folder" |
| 42 | Fixes, Trial control | main (shorter) and P: Trial |
| 46 | Proof | main (shorter, "never change it unasked") and P: Proof |
| 51 | shared working branch, release | main (dirty files, only on request) and P: Shared working branch |
| 55 | idle notice | main, reworded: one more call, no text |
| 56, 65 | report, Verify, proof PDF | main, now through `unigent result` |
| 96 | pull requests | main (ask first, dry run, publishes files, never merge) and P: Pull requests |
| 112-120 | onboarding, Records local, setup, base proposal, groups, trust | P: Onboarding; main keeps trust, groups, and when to read it |
| 116 (last sentence) | report a failed dispatch setup | main, under Dispatch (also in P: Onboarding) |
| 123 | task records and Records setting | main, reworded |
| 131 | groups | P: Groups; main keeps "nothing crosses client groups" |
| 133-151 | command table | P: Commands (two rows added); main keeps its rules (request-only push/pr/release, approve, confirm, sync-groups, no pasted logs) |
Deploy (live changes only): none; dev mode already runs this checkout.
How to check the live app (live changes only): not a live change.
Decisions:
- Skills: `skillOverrides` per bundled skill, not `disableBundledSkills` (net 3.7k worse: the Workflow tool then carries the whole workflow-authoring text). `workflow-authoring` stays on for the same reason. The list of bundled names is in session_args; a newer bundled skill stays on until added.
- A brief keeps a skill by writing `/name`, "name skill", "skill `name`" or a hyphenated name (dataviz too); everyday words such as "run" or "loop" alone do not count.
- "Still working" idle notice: nothing can both check and re-arm, so it is the status check plus one call, with no text.
- A deleted `autoCompactWindow` key is added back; any value the owner set stays. The home project value wins over one set in user-level ~/.claude/settings.json.
- The orchestrator also gets `Bash(unigent result:*)` in its allow list.
- Not done, outside the brief: `disableWorkflows` would save about 2.1k more per task session; claude.ai synced skills are most of the remaining 3.7k listing.
- Process: edited in a scratch clone, but the first fast-forward into the live worktree happened before the verifier ran, so its findings were live for a short time.
- Short probe sessions (named probe-*) ran in this worktree and were removed; the plugin's hooks may have logged them like any session.
Open questions: none
