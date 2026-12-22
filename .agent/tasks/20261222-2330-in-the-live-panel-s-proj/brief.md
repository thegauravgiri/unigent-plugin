# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: In the live panel's Projects tab, group agents by task inside each project: project, then task, then agents. Tasks are collapsible like projects. Fix the agent naming that broke.
Done when:
- Three levels, each collapsible with ▸/▾ (click, Enter, → expands; ← or click collapses):
  ```
  ● ▾ sherpa-pulse          running  2 tasks · 1 working          24m
      ├─ ● ▾ Attack visuals plan   working  …                     24m
      │     ├─ ● lead              working  Building the story cards 24m
      │     └─ ✓ researcher        done     Research attack-visual…  20m
      └─ ✓ ▸ Release 0.3.4         done     2 agents               1h
  ```
  The task row has a readable title, taken from the result's Summary or the brief's Goal, shortened to whole words. It is not a cut-off slug like "auto resume continu", "research verify pr…" or "why about 65". The task row shows its state, the agent count and how many are working.
  Agent rows are named by role only: lead, researcher, verifier, designer, builder, planner. Never by the task slug.
- Each helper sits under its own task's row, never beside another task's lead. Today "verifier" from the redesign task sits beside "auto resume continu" (see the attached screenshot, context/panel-task-grouping-2026-12-22.png).
- The task with a working agent starts expanded; finished tasks start collapsed. Only one level of the tree is opened by a click.
- A project with exactly one task may show that task's agents directly under the project, if that reads cleaner. Say which you chose.
- The agent NOTE column shows what the agent is doing in plain words: the result summary, the task goal, or the last assistant sentence. Never a raw tool command. In the screenshot it showed "sed '' 's" and "git check-ignore .env.local".
- The close actions (x on an agent, f for finished) still work. Add "close all agents of this task" on a task row, with the same y/n per session.
- Negative tests:
  - two tasks in one project, each with helpers, render as two separate groups;
  - a helper is never shown under another task;
  - long titles cut at a word boundary;
  - a raw command never appears as a note;
  - 44 columns, three levels open: no wrap, and the tab row stays at the bottom.
- `claude plugin test .` passes. result.md has a 70-column frame of a project with two tasks, one open and one closed.
Context:
- This project uses a shared working branch: commit on `dev`, in the shared worktree.
- The owner runs dev mode on that branch and reloads to see changes.
- The agent tree, task labels and close actions came from tasks 20261222-2030-find-out-whether-claude and 20261222-2117-let-the-owner-close-task. Helper metadata is in each session's subagents/agent-*.meta.json.
Read first: the project's CLAUDE.md, the handoffs of those two tasks
Tools: claude plugin test ., git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: the title animation (a separate task); anything under ~/.claude; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format


Attached files (in /Users/gauravgiri/Developer/unigent-plugin/.git/unigent/tasks/20261222-2330-in-the-live-panel-s-proj/context/):
- panel-task-grouping-2026-12-22.png
