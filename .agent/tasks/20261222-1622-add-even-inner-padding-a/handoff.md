# Handoff
Goal: Add a fixed row of view tabs at the bottom of the unigent panel, switched by click or key.
Done: Added tab (which view) and lists (ledger and queue cells) atoms; buildLists reads ledger.md (newest 50 rows, newest first) and queue.md; refreshBoard refreshes both. The board's main area shows the existing projects body on the Projects tab, otherwise a capped list: agents (name, level, state, age), registry (name, status, level, task), ledger, queue, questions (the needs group). The tab row sits after the body, inside the padding; the active tab is in brackets and cyan. Narrow (under 60 columns) uses short labels: Proj, Agents, Reg, Ledger, Queue, Qs.
Next: Owner review. Possible follow-ups: scroll instead of the "+N more" cap; a key-free mode when the answer box has focus.
Files touched: panel/register.tsx, panel/types/index.d.ts, panel/tests/render.test.tsx, task record.
How to verify: from the worktree root, `claude plugin test .` (27 pass). For the tabs by eye: the FRAME lines show "[Projects] Agents Registry Ledger Queue Questions" at 70 columns and "[Proj] Agents Reg Ledger Queue Qs" at 44. Negative tests: an 80-row ledger at 44 columns still shows the tab row and "+68 more"; an empty queue shows "No queued work".
Deploy (live changes only): not applicable (Live change: no).
How to check the live app (live changes only): not applicable.
Decisions: Keys: p Projects, a Agents, g Registry, l Ledger, u Queue, q Questions. p is also used by the agent peek view, but that view has no tab row. Lists are capped at 12 lines with a "+N more" line rather than scrolling, so the tab row can never be pushed out. The ledger is read only (ledger.md, queue.md are never written). Version stays 0.3.3; no release.
Open questions: Whether plain letter hotkeys should be off while the answer box has focus; whether 12 lines is the right cap.
