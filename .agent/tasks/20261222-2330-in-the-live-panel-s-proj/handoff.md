# Handoff
Goal: Group the live panel's agents by task inside each project and fix their naming.
Done:
- Three levels (project, task, agents) with fold on press, Enter and arrows; tree lines; role-only agent names.
- Task title: brief Goal's first sentence (a leading "In …, " clause dropped), else result Summary, else slug words; release tasks are "Release x.y.z". Cut after whole words when drawn.
- Notes: result summary, last assistant sentence or goal; a raw command line is dropped.
- Helpers sit under the task they were started for, also when a follow-up moved their session to a new task (from the ledger's session rows).
- Task row selected: footer button x "close all agents of this task", y/n per session; sessions that must stay say why.
Next: owner checks it live.
Files touched: see result.md.
How to verify: `claude plugin test .`; negatives are under "project, task, agents" in panel/tests/render.test.tsx and the titles/notes tests in close.test.tsx.
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- A project with one task still shows its task row: the title and close-all live there.
- Waiting tasks also start open, since they need an answer. The owner's open/close choice then stays.
- Project rows count tasks ("2 tasks · 1 working"), not agents; with only your own sessions they count agents.
- Your own (non-unigent) sessions have no task: listed beside the tasks as `session`, grouped as "Your own session" only when they have helpers.
- Role names: Explore is shown as researcher, Plan as planner, general-purpose as `helper` (no accurate role among the listed ones). Other agent types keep their own name.
- Below 60 columns an open tree drops the STATE word (the mark says it) and a busy task's count reads `2/4 busy`.
- A collapsed project row no longer shows the registry's task text; the task titles replace it.
Limits:
- Titles are cut from the goal's own words, not summarised ("Attack visuals plan" would need that). A goal starting with a long branch name can cut to "Make…" in a narrow column.
- The detail and peek views still show tool activity as before; the change covers the list's NOTE column.
- The command filter is a heuristic (known program names plus flags, quotes, operators or paths).
- Not tried in a real running panel; `tsc -p panel` not run (tsc is not installed).
- CHANGELOG and version untouched (not a release).
Open questions:
- none
