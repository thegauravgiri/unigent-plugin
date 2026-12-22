# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Finish the live panel redesign you started (same task): commit the uncommitted build, make the tests pass, run the critique review, fix what it finds, and write result.md and handoff.md.
Done when:
- The uncommitted build in .claude/worktrees/agent-afc04d230c113f01b (panel/register.tsx, panel/model.ts, panel/tests/draw.ts, the fixtures, the render tests, the types) is committed on feature/live-board-lists. Run claude plugin test . and get it passing first.
- One separate verifier review of the rendered frames at 44, 70 and 100 columns against the original brief's criteria (brief.md in the task folder), then fixes. At most one more review round if the first finds real problems.
- All the original Done-when items hold: rainbow title with a narrow fallback, every tab a proper list with selection, Enter/Esc, the tab row always visible (80 ledger rows at 44 columns), and empty states.
- result.md includes the final 70-column text frames of each tab and the test counts.
- Write result.md before about 40 minutes have passed, even if a review round is still open, so nothing is lost again.
Context: The previous run hit its 90-minute budget at 18:35 without a result. Read plan.md, decision.md, facts.md and mockups.md in the task folder first.
Read first: the task folder's plan.md, decision.md, facts.md, mockups.md
Tools: claude plugin test ., git
Helper: none (L3, verifier subagent)
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: the full plugin test run
Out of bounds: anything under ~/.claude (read only); main directly; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
