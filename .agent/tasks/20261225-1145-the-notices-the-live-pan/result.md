# Task result
Status: done
Summary: Both panel notices are now bordered boxes with a × that Esc also closes, and the switch notice says why the chat opens through the agent view (no plugin API can switch it, so the steps stay). It closes by itself when you move off the agent in the panel or the agent gets a new message; Claude Code doesn't report that you came back, so a look without either leaves it until × or Esc.
Evidence: `claude plugin test .` 118 pass, 0 fail; `bin/unigent typecheck` ok
tests/e2e.sh: 537 passed, 0 failed; origin/main fetched and merged (already up to date)
Files changed: panel/register.tsx, panel/tests/{home,keys,render}.test.tsx, .agent/tasks/20261225-1145-the-notices-the-live-pan/
Branch: dev
Open questions: none
Next step: Reload the panel and look at the two notices in your terminal; they were checked only in the test drawing.
Lesson candidate: A Claude Code plugin can't tell which session the owner is viewing in the agent view, or switch it.
