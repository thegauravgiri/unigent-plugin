# unigent

**One conversation for all your projects.** You talk to a single Claude Code session, the orchestrator. It sends each request to a background session working inside the right project, keeps track of everything that is running, brings their questions back to you, and reports when the work is done. You never switch terminals to babysit an agent.

```
you ──▶ unigent (orchestrator) ──▶ project-a session   (background, its own branch)
                               ├─▶ project-b session   (background, its own branch)
                               └─▶ project-c           (idle, ready)
```

Requires Claude Code with background sessions (`claude --bg`), git and python3. Built and tested on macOS.

## Why you might want it

- **You stay free.** Ask for a change in project A, then keep chatting about project B. Work runs in the background; you get a notification and a short report when it lands.
- **Every project keeps its own brain.** Each session runs in the project's folder with that project's `CLAUDE.md`, tools and settings. Nothing leaks from one client's project into another's.
- **Work never lands on your branch by surprise.** In a git repo every task runs in its own worktree on its own branch. You review and merge; your working copy is untouched.
- **Nothing leaves your machine unless you say so.** Sessions never push, deploy or delete on their own. When you say "push it", unigent shows you the branch, remote and commits first, never force-pushes, and refuses shared branches such as `main` or `dev`.
- **It spends tokens like they are yours.** Each request gets the cheapest level that can do it, with caps and time budgets enforced by scripts rather than good intentions.
- **Questions find you.** When a background session needs a decision, it appears in your orchestrator conversation word for word, with its options. You answer there; your words are passed on unchanged.
- **Context survives a new laptop.** Briefs, plans, results and handoffs are committed with the work in each repo (`.agent/tasks/<id>/`), so a fresh clone, a teammate or another tool can pick up where a task stopped.

## Features

### Routing and continuity
- Registry of your projects with their state: working, waiting for you, idle, stopped, dormant.
- Resumes a task's own session if it was active within the hour; otherwise starts fresh from the task's handoff, so long-dead conversations never bloat new work.
- Ledger of every event (dispatched, finished, replied, pushed, stopped), with counts and times only, no content.
- A watchdog stops a session that keeps working past its time budget. Waiting for you never counts against the budget.

### Escalation ladder (cost control)
| Level | What runs | Used for | Budget |
| --- | --- | --- | --- |
| L0 | one short low-effort run | lookups, one-file edits | 10 min |
| L1 | one agent: plan, build, self-check | most tasks (default) | 30 min |
| L2 | L1 plus one read-only helper | large reading or independent checks, with a stated reason | 45 min |
| L3 | a lead plus up to 3 role subagents in separate worktrees | large or parallel work, only after L1/L2 hit a real limit, and only with your approval | 90 min |

Role subagents ship with the plugin: `unigent:researcher` (read-only, sourced briefs), `unigent:verifier` (checks the result against the brief, including a negative test), `unigent:builder` (writes in its own worktree) and `unigent:designer` (UI and structure options). Subagents cannot spawn more subagents.

**Usage modes** you set from your plan's usage: green (everything, L3 with approval), amber (L0 and L1 only, one at a time), red (queue new work), freeze (dispatch nothing). Caps: 2 working sessions at once, 1 at L3, about 6 tasks a day at L1 and above.

### Onboarding your projects
- Scans your projects folder and shows each candidate's last commit, whether it is a git repo, whether it has rules (`CLAUDE.md` or `AGENTS.md`), and whether Claude Code trusts it.
- Pick "4 most recent", "ready now", "all", or by number. Projects without rules are registered **dormant**; one command has a session write a `CLAUDE.md` for you to review.
- **Multi-repo folders are handled.** A folder holding `backend/` and `frontend/` as separate repos becomes two projects that share the folder's `CLAUDE.md`. Cross-repo features run as one task per repo, the second briefed with the first one's handoff.
- **Groups** for shared rules across projects of the same client, with skills synced into each project. Nothing crosses client groups without your approval.

### Knowledge that accumulates, under review
Each result can carry a "lesson candidate". These collect in an inbox you review weekly; only what you promote becomes a pattern that later briefs hand to sessions. Agents never write to shared knowledge themselves.

### Hygiene
- Finished sessions, merged worktrees and merged task branches are cleaned up automatically, but only unigent's own. Never your sessions, never unmerged work.
- Transcripts are archived to your private home folder; per-project turn logs are kept for you, not fed back into prompts.
- No AI co-author trailers on commits, ever.

## Install

```
/plugin marketplace add thegauravgiri/unigent-plugin
/plugin install unigent@unigent
/unigent:setup            # creates ~/unigent (or pass a folder) and links it to the plugin
```

Then open the orchestrator with `~/unigent/scripts/start.sh`, accept the trust prompt, and run `/unigent:onboard`. For each project, run `claude` in its folder once and accept the trust prompt; only you can grant that.

## Everyday use

Talk to the orchestrator in plain words ("fix the failing login test in api", "push api", "what's running?"), or use the commands:

| Command | Does |
| --- | --- |
| `/unigent:status` | every project's state, waiting questions, queue |
| `/unigent:task <request>` | route a request to a project session |
| `/unigent:questions` / `/unigent:reply <project> <answer>` | see and answer what sessions ask |
| `/unigent:push <project> [branch]` | push a task branch after showing what goes out |
| `/unigent:onboard [selection]` | find and register projects |
| `/unigent:cleanup [project]` | clean up finished sessions and merged worktrees now |
| `/unigent:mode [green\|amber\|red\|freeze]` / `/unigent:queue` | usage mode and queued work |
| `/unigent:setup [folder]` | one-time setup on a machine |

## How it is split

- **This plugin (public):** scripts, hooks, role subagents, templates, the orchestrator's rules (`templates/orchestrator.md`) and the commands. No data.
- **Your home folder (private):** `registry.md`, `ledger.md`, `briefs/`, `knowledge/`, `groups/`, `history/`. It holds project names and paths, so keep it in a private repo if you version it. Its `scripts/` and `templates/` are links into the installed plugin, refreshed at every session start, so plugin updates reach you without copying anything.

## Other tools: Antigravity, Codex and friends

unigent runs its sessions with Claude Code today, because the things that make it hands-off are Claude Code features: background sessions you can list, stop and resume (`claude --bg`, `claude agents`); lifecycle hooks that report results and questions; worktree isolation per task; per-session settings and tool limits; and plugin-shipped role subagents.

What is **not** tied to Claude Code is the work itself. Every task leaves plain files in the repo: `brief.md`, `plan.md`, `result.md` and `handoff.md` under `.agent/tasks/<id>/`. Projects can keep their real rules in `AGENTS.md`, which Codex, Antigravity, Cursor and others read. So any agent tool can pick up a task by reading `AGENTS.md` and the task's `handoff.md`. The registry already records which tool a project uses.

Running other tools as first-class sessions (dispatch, status, questions and results through the same orchestrator) needs one adapter per tool for starting, listing and stopping a run and for reporting its result. That is on the roadmap; see `docs/spec.md` for the design and the current handoff path to Antigravity.

## Changing the plugin

Test a change before publishing it:

```
cd ~/Developer/unigent-plugin          # your local checkout
scripts/dev-mode.sh on                 # Claude Code now runs this checkout, unpushed edits included
# edit, restart the orchestrator, try a small task on a sandbox project
scripts/dev-mode.sh off                # back to the published GitHub version
```

To publish: raise `version` in `.claude-plugin/plugin.json`, commit, push, then `claude plugin update unigent@unigent`. `scripts/dev-mode.sh status` shows which copy is active.

Design and rationale: `docs/spec.md`.
