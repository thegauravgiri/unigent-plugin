# Task result
Status: done
Summary: In a background orchestrator, "o: chat" now runs `claude attach` at once and shows the "Switch the main window" notice, with the reason, only if that fails; a normal terminal is unchanged. The real agent view switch is untested (check below).
Evidence: `claude plugin test .` 122 pass, 0 fail; `bin/unigent typecheck` ok
`tests/e2e.sh` 537 passed, 0 failed; origin/main fetched and merged (already up to date)
Check: reload the panel, select a running agent, press o: the main window should switch to it at once; press ← then pick unigent to return (if that list is inside the agent's own window, press Esc instead).
Files changed: panel/register.tsx, panel/tests/home.test.tsx, README.md, .agent/tasks/20261226-2221-o-chat-in-the-live-pane/
Branch: dev
Open questions: none
Next step: Reload the panel and run the check above.
Lesson candidate: A plugin panel cannot switch the agent view through the API (2.1.358); `$.process.run(['claude','attach',id], {terminal: true})` is the only direct way, and a failure shows only as a rejection or an exit code.
