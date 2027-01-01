# unigent

**One conversation for all your projects.** You talk to a single Claude Code session, the orchestrator. It sends each request to a background session working inside the right project, keeps track of everything that is running, brings their questions back to you, and reports when the work is done. You never switch terminals to babysit an agent.

```
you ──▶ unigent (orchestrator) ──▶ project-a session   (background, its own branch)
                               ├─▶ project-b session   (background, its own branch)
                               └─▶ project-c           (idle, ready)
```

Requires Claude Code with background sessions (`claude --bg`, agent view), git, and Python 3.8+. Works on macOS and Linux (an end-to-end suite of more than 100 checks covers it, including bash 3.2), and is built for WSL and Windows with Git for Windows (its Git Bash runs the scripts and hooks); Windows has been reviewed but not yet run on a Windows machine, so reports are welcome.

**What it adds to Claude Code's own agent view.** Agent view lists and steers background sessions. unigent is the layer that decides *which* session, *how much* it may spend, and *what it may never do*: one conversation across all your projects, cost levels tied to your real usage limits, client isolation, guard rails enforced by hooks, and task records that travel with the repo.

## Why you might want it

- **You stay free.** Ask for a change in project A, then keep chatting about project B. Work runs in the background; you get a notification and a short report when it lands.
- **Every project keeps its own brain.** Each session runs in the project's folder with that project's `CLAUDE.md`, tools and settings. Nothing leaks from one client's project into another's.
- **Work never lands on your branch by surprise.** In a git repo every task runs in its own worktree on its own branch. You review and merge; your working copy is untouched.
- **Nothing leaves your machine unless you say so.** Sessions never push, deploy or delete on their own. When you say "push it", unigent shows you the branch, remote and commits first. A hook in every task session blocks force pushes and pushes to shared branches such as `main` or `dev`, so this holds even if a model ignores its instructions.
- **It spends tokens like they are yours.** Each request gets the cheapest level that can do it, with caps and time budgets enforced by scripts rather than good intentions. With the usage guard on, it reads your real 5-hour and weekly limits and slows down on its own at 80% and stops starting new work at 95%.
- **Questions find you.** A background session that needs a decision ends its turn with the question and its options; you get a desktop notification and the question appears in your orchestrator conversation word for word. You answer there; your words are passed on unchanged and the session continues where it stopped.
- **Context survives a new laptop.** Briefs, plans, results and handoffs are committed with the work in each repo (`.agent/tasks/<id>/`), so a fresh clone, a teammate or another tool can pick up where a task stopped. For a repo other people share, `unigent reg set <project> Records local` keeps them on your machine instead.

## Features

### Routing and continuity
- Registry of your projects with their state: working, waiting for you, idle, stopped, dormant.
- Resumes a task's own session if it was active within the hour; otherwise starts fresh from the task's handoff, so long-dead conversations never bloat new work.
- Ledger of every event (dispatched, finished, replied, pushed, stopped), with counts and times only, no content.
- A watchdog stops a session that keeps working past its time budget. Waiting for you never counts against the budget, and a session whose subagents are still working is left to finish. A session it does stop leaves an interim `result.md` saying what was found.
- **Auto-resume after network errors**: when a task session's turn ends on a transient failure (for example a response cut off because the computer went to sleep or the connection was lost, `getaddrinfo ENOTFOUND`, `read ECONNRESET`, "the response stopped arriving", HTTP 502/503/529 "overloaded") instead of a result or a question, unigent waits 1, then 3, then 10 minutes and continues the same conversation with a note labelled as the orchestrator's: "your last turn failed on a network error; continue where you were". A retry that falls due while the machine sleeps runs on wake (or at the next `status` if the computer restarted). Any other API error marks the project `failed` at once. At most 3 attempts per task, each a ledger row (`auto-resume`). After the last one the project shows `failed`, the ledger records `auto-resume-gave-up` and you get one notification. It never resumes a paused session, one waiting for you, one that wrote a result, or one past its time budget or in usage mode red/freeze. Turn it off with `off` in `auto-resume` in your home folder; change the backoff (and so the limit, up to 5) with minutes in `auto-resume-delays`, e.g. `2 5 15`. Without either file it is on with 1, 3, 10.
- **Signed approval for high-risk steps** (opt-in): put `signed` in `approval` in your home folder. Then a task session about to touch production, migrations, authentication or billing no longer accepts a relayed "yes" as approval; it ends with a question that names the command for you to run yourself, in your own terminal or with the `!` prefix: `unigent approve my-project "run the migration on staging"`. That writes an HMAC-signed record (key in `.unigent/approval.key`, mode 600, never printed) into the task folder, which the session checks with `unigent approve --verify`. A guard hook denies the command and key reads to the orchestrator and to task sessions. Without the setting nothing changes. See "Signed approval" in `docs/spec.md` for what this protects against and what it does not.
- The orchestrator asks Claude Code to tell it when a session goes idle (native cross-session messaging), so it reports results without polling.

### Escalation ladder (cost control)
| Level | What runs | Used for | Budget |
| --- | --- | --- | --- |
| L0 | one short low-effort run | lookups, one-file edits | 10 min |
| L1 | one agent: plan, build, self-check | most tasks (default) | 30 min |
| L2 | L1 plus one read-only helper, named in the brief: a plan critic, a diff verifier or a researcher | costly-to-redo plans, independent checks or large reading, with a stated reason | 45 min |
| L3 | a lead plus up to 3 role subagents in separate worktrees | large or parallel work, only after L1/L2 hit a real limit, and only with your approval | 90 min |

Role subagents ship with the plugin: `unigent:researcher` (read-only, sourced briefs), `unigent:verifier` (checks the result against the brief, including a negative test, or criticises the plan before anything is built), `unigent:builder` (writes in its own worktree) and `unigent:designer` (UI and structure options). Subagents cannot spawn more subagents.

**Usage modes**: green (everything, L3 with approval), amber (L0 and L1 only, one at a time), red (queue new work), freeze (dispatch nothing). You set one; with the usage guard on (`unigent usage --install`, which keeps any status line you already have), your real 5-hour and weekly usage can make it stricter, never looser: 80% means amber, 95% means red. Real usage comes from Claude Code's status line, the only place that sees the limits: `unigent usage --install` makes the status line a small recorder (`scripts/hooks/usage-tap.sh`; yours keeps showing behind it) that saves a snapshot after each reply, and `unigent usage --uninstall` restores the old one. A snapshot older than 6 hours, or with values that cannot be true (a reset time in the past or more than 8 days away, no timestamp), is shown as `usage: unknown (snapshot from <time>, stale)`, never as a number. Caps: 2 working sessions at once (sessions waiting for you do not count; `max-working`, up to 4), 1 session per project (`project-slots`, up to 3), 1 at L3, 6 tasks a day at L1 and above (set your own number in `daily-cap` in your home folder).

**Attachments**: `unigent dispatch <project> <level> <brief> --attach <file>` (repeat for more) copies a screenshot, log or PDF into the task's `context/` and lists it in the brief. Files over 25 MB (`UNIGENT_ATTACH_MAX_MB`) and missing files are refused. The orchestrator first copies anything you send into `attachments/` in your home folder, because temp screenshot folders are cleaned quickly.

**Session reuse**: when a project's last session has finished (its result says done) but is still open and idle, a new task does not wait for it. Dispatch stops that session at once (result done or failed), keeping its conversation, and starts the new task; the ledger records `reused`. Put a number in `reuse-idle-minutes` in your home folder to make it wait that many idle minutes first. Stopping a session also stops processes it started, such as a dev server: dispatch prints the long-running ones it can see (command name and process id) before it stops it, so restart them in the new task if you need them. A brief with `Fixes: <task id>` for that session's task continues it in place instead. Working, waiting and paused sessions are never stopped. Turn it off by putting `off` in `session-reuse` in your home folder.

**Two L3 tasks at once**: `l3-slots` in your home folder (default `1`, the old rule) set to `2` lets a second L3 task run beside the first: for a different project, or for the same one when `project-slots` allows it. The total working cap still applies.

**More than one session on a project**: put `2` or `3` in `project-slots` in your home folder (default `1`) and, if you want more than 2 working sessions in total, up to `4` in `max-working`. Each extra session gets its own task worktree and branch. A project with a shared working branch has one worktree, so it stays at 1, and dispatch tells you. `unigent status` lists the extra sessions; when a project has more than one, name the one you mean: `unigent pause <project> <session|task>`, `unigent reply <project> "<answer>" --session <session|task>`, `unigent dispatch … --resume --session <session|task>`. With two tasks of one project working at once, their branches can conflict when you merge them.

### Onboarding your projects
- Scans your projects folder and shows each candidate's last commit, whether it is a git repo, whether it has rules (`CLAUDE.md`, `AGENTS.md`, or a git-ignored `CLAUDE.local.md`), and whether Claude Code trusts it.
- Pick "4 most recent", "ready now", "all", or by number. Projects without rules are registered **dormant**; one command has a session write a `CLAUDE.md` for you to review. To keep it out of git, use `unigent dispatch <project> L1 - --bootstrap --local`: it writes `CLAUDE.local.md`, never commits it, and is automatic for a `Records local` project.
- **Multi-repo folders are handled.** A folder holding `backend/` and `frontend/` as separate repos becomes two projects that share the folder's `CLAUDE.md`. Cross-repo features run as one task per repo, the second briefed with the first one's handoff.
- **Groups** for shared rules across projects of the same client, with skills synced into each project. Nothing crosses client groups without your approval.

### Worktree setup and test baselines (opt-in per project)
A fresh task worktree has no installed dependencies, so sessions used to rediscover setup, and re-check "the same N failures as the base branch" by hand. Onboarding now proposes both, from what the repo shows (`package-lock.json`, `pnpm-lock.yaml`, `yarn.lock` -> install; `composer.lock` -> `composer install`; `uv.lock`, `poetry.lock`, `requirements.txt` -> environment sync, with a note about editable installs that point at the main checkout; the test runner: pytest, vitest, jest, phpunit, pest, `go test`). Nothing is saved until you confirm: `unigent onboard --setup <project> --apply` (edit with `--setup-cmd '<cmd>'`, `--test-cmd '<cmd>'`, `--runner <name>`).
- **Where it is stored:** your private home (`projects/<project>/project.conf`, the default), or `--store project` for `.unigent/project.conf` in the repo, shared with teammates. The repo file is only used while it still matches the exact content you confirmed (a hash is kept in your home), so a later commit cannot change what runs on your machine unnoticed.
- **Dispatch** runs the setup commands in each new task worktree before the session starts: 240 s in total (`UNIGENT_SETUP_TIMEOUT`), output logged to the task folder's `setup.log` with secrets masked. A failure or timeout is told to the session in its prompt, never fatal.
- **User-local tools:** setup and test commands run with your normal PATH first, then your login shell's PATH (captured once with `$SHELL -l -c`, cached 24 h in the home's `cache/login-path`; project files are never sourced), then common user-local dirs that exist (`~/.local/bin`, `~/.cargo/bin`, `~/.volta/bin`, `~/.pyenv/shims`, pnpm's home, `~/.bun/bin`, `~/go/bin`). Entries are only appended, so nothing found today moves. Put `off` in the home file `setup-path` (or set `UNIGENT_USER_PATH=off`) to keep the old PATH. If a command is still not found, the setup log, the dispatch line and the session's prompt name the tool and the fix, e.g. `pnpm: command not found. Fix: run corepack enable once`, or `setup: PATH="$HOME/<dir>:$PATH" <command>`.
- **Placeholder config:** Claude Code's own [`.worktreeinclude`](https://code.claude.com/docs/en/worktrees.md) file copies git-ignored files into new worktrees; use it for placeholder test config. Unigent also supports `copy: <relative file>` lines, but never copies `.env*`, keys or credentials unless you add `copy-secrets: yes` to the home config for that project (a warning is logged).
- **Baseline:** the first task on a base commit records which tests already fail there (`unigent baseline record`, cached by commit under `baselines/<project>/`); the session then runs `unigent baseline diff` and reports only new failures. Runners with failing-id extractors: pytest, vitest/jest, phpunit/pest, go; anything else falls back to the exit code plus the last lines.
- No config means no change: projects keep working exactly as before.

### Merged work, live changes, lessons and your usage

- **Light checks:** a brief line `Checks: light` (default `full`, as before) tells the session to verify a small change in proportion: a build or syntax check plus one targeted check of what changed, with no full screenshot sets, Lighthouse runs or multi-format regeneration unless the change touches them. Meant for a two-line copy edit or swapping one image, not for live or high-risk work. `unigent reply <project> "<answer>" --checks light` asks the same of a follow-up.
- **Live changes:** a task whose brief says `Live change: yes` stays listed by `unigent status` as "merged, not confirmed" after its branch is merged, with the build run for the merge commit when the host shows one (GitHub Actions through `gh`, Azure Pipelines through `az`, GitLab CI through `glab`; otherwise "unknown"). Check the app as the task's `handoff.md` says, then `unigent confirm <task> [note]`.
- **After-merge hook:** put an executable `hooks/after-merge` in your home and it runs once when unigent sees a task's branch merged, with five arguments: task id, project, branch, pull request id (`-` if none), result.md path. None ships. Neutral example, a note in a file you keep:

  ```bash
  #!/usr/bin/env bash
  # $1 task, $2 project, $3 branch, $4 pull request id, $5 result.md
  echo "$(date +%F) merged $2 $1 ($3, PR $4)" >> "$HOME/merged-notes.txt"
  ```

  Creating a tracker item works the same way: call your tracker's CLI or API from the script. Keep tokens in environment variables, not in the script.
- **Lessons:** `unigent lessons` dedupes `knowledge/inbox.md`, groups it by project and group and writes draft proposals under `knowledge/proposals/`. It applies nothing; lessons from a group's projects stay in the group.
- **Report:** `unigent report [--since DATE]` shows counts and times from the ledger and inbox only, with plain suggestions when a pattern is clear.
- **Token cost:** `unigent report --tokens [--since DATE]` shows what the orchestrator and each task level cost at list prices, from the usage counters in the transcripts (never their text). It is an estimate, not your bill.

### Keeping token use down
- The orchestrator compacts at 150,000 tokens (`autoCompactWindow` in your home's `.claude/settings.json`; your own value is never changed, but a deleted key is added back). Task sessions compact at 250,000 and keep 12,000 characters of a command's output, with the rest saved to a file.
- Claude Code's bundled skills are turned off in task sessions, unless the brief names one (one, `workflow-authoring`, stays on because leaving it out costs more). Plugin, user and project skills stay.
- `unigent result <project> [task]` prints what a report needs in one short output.

### Your preferences
Settings that are yours, not unigent's, go in `prefs.md` in your home folder. The plugin ships none. The first one is which git-host account to push with, per project, group or remote owner:

```
unigent prefs set gh-account owner=<owner> work-account
unigent prefs set gh-account project=my-app personal-account
unigent prefs                  # show them
```

`push` and `pr` then switch `gh` to that account (GitLab and Azure DevOps: check it and tell you how to sign in) and say which they used. If they cannot, nothing is pushed. Without a preference nothing changes. Over SSH your SSH key decides, and the command says so. Details: "Personal preferences" in `docs/spec.md`.

### Knowledge that accumulates, under review
Each result can carry a "lesson candidate". These collect in an inbox you review weekly; only what you promote becomes a pattern that later briefs hand to sessions. Agents never write to shared knowledge themselves.

### Proof of output: see what changed

- A task that changes something you can see (UI, a generated document or video, CLI output) captures it once at the end: at most 6 screenshots and one 30 s recording (3 screenshots with `Checks: light`). Backend, docs and config work captures nothing.
- You get a PDF of the screenshots on your machine, and the result has a `Verify:` line saying where to look. `unigent pr` posts one "Screenshots for review" comment with GIFs (`--no-proof` skips it; the PDF is never uploaded). Capture files are never committed.
- Brief line `Proof: auto | screenshots | video | none`; `off` in the home file `proof` turns it off. A public repository gets file names only unless the brief asks for proof by name.
- Attaching needs `gh` 2.99+ on GitHub.com; GitHub Enterprise Server gets file names only. `ffmpeg` makes the GIFs and Chrome or Chromium the PDF; without them you get fewer extras, never a failed task.
- Optional preview link per project: `unigent reg set <project> Preview 'https://deploy-preview-{pr}--example.netlify.app'`.

### Guard rails
- A PreToolUse hook in every task session denies force pushes, `+ref` and delete refspecs, `--mirror`/`--all`/`--tags`, pushes to `main`, `master`, `dev`, `develop`, `staging`, `production` and `release*`, a bare `git push` from those branches, and `gh pr merge` / `gh repo delete`.
- Task sessions cannot open question dialogs nobody would see, cannot spawn general-purpose agents, and hold messages from other sessions.
- Credential-shaped strings (GitHub, OpenAI-style, Slack, AWS and Google keys, JWTs, private keys, `password=`/`token=` values) are masked before anything is written to logs, the registry or the lessons inbox.

### Hygiene
- Each project has a **base branch**: task branches start from it and "merged" means merged into it. By default it is the remote's default branch; if your team merges into `dev` or `develop`, onboarding proposes that (it asks once, only when the branch exists on the remote and recent merges target it), or set it any time: `unigent reg set <project> Base develop`. Pull requests target the base; cleanup deletes a task branch only once it is in `origin/<base>`.
- A project can instead use **one shared working branch** (off by default): `unigent reg set <project> Work dev`. Every task then commits on `dev`, one after another, in one persistent worktree, and `unigent release <project>` fast-forwards the base branch from it. `unigent reg set <project> Work -` turns it off. See [Changing the plugin](#changing-the-plugin) for an example.
- Finished sessions, merged worktrees and merged task branches are cleaned up automatically, but only unigent's own. Never your sessions, never unmerged work. Task branches get standard names (`feature/<slug>`, `fix/<slug>`, `chore/<slug>`, `docs/<slug>`); each task records its branch name, and cleanup only touches branches a task recorded (plus old `worktree-*` ones), never one that merely looks similar.
- Transcripts are archived to your private home folder; per-project turn logs are kept for you, not fed back into prompts.
- No AI co-author trailers on commits, ever.

## Install

```
/plugin marketplace add thegauravgiri/unigent-plugin
/plugin install unigent@unigent
/unigent:setup            # creates ~/unigent (or pass a folder) and links it to the plugin
```

Then open the orchestrator with `~/unigent/start` (or `cd ~/unigent && claude`), accept the trust prompt, and run `/unigent:onboard`. For each project, run `claude` in its folder once and accept the trust prompt; only you can grant that. Optional: `unigent usage --install` turns on the usage guard.

Windows: install Git for Windows first (Claude Code uses its Git Bash for the Bash tool and hooks) and Python 3.8+ (`python`, `python3` or the `py` launcher all work). WSL works like Linux.

## Everyday use

Talk to the orchestrator in plain words ("fix the failing login test in api", "push api", "what's running?"), or use the slash commands. Inside Claude Code every step is also a `unigent <command>` on the Bash tool's PATH (`unigent help`).

| Command | Does |
| --- | --- |
| `/unigent:status` | every project's state, waiting questions, queue |
| `/unigent:task <request>` | route a request to a project session |
| `/unigent:questions` / `/unigent:reply <project> <answer>` | see and answer what sessions ask (`--context "<facts>"` adds facts the orchestrator checked, kept apart from your words) |
| `/unigent:push <project> [branch]` | push a task branch after showing what goes out |
| `/unigent:pr <project> [branch]` | push a task branch and open a pull request into the project's Base (GitHub, Azure DevOps or GitLab, chosen from the remote URL; with no CLI it pushes and prints the link) |
| `/unigent:onboard [selection]` | find and register projects |
| `/unigent:cleanup [project]` | clean up finished sessions and merged worktrees now |
| `/unigent:mode [green\|amber\|red\|freeze]` / `/unigent:queue` | usage mode and queued work |
| `/unigent:setup [folder]` | one-time setup on a machine |

## Live board

A panel beside the chat that shows what every project is doing. It comes with the plugin (a Claude Code mod in `panel/`), so there is nothing extra to install and no setting to add; it needs a Claude Code version that runs plugin hooks modules. It loads in every session where the plugin is enabled, including task sessions:

- In the orchestrator (the session started in your home folder) it opens by itself.
- In any other session, including an agent session, it only offers `/unigent` and `/agent <project>` (one project's running agent), and reads nothing until you use one.
- Without a home folder it says `unigent home not set up: run /unigent:setup`.

Docked beside the chat (a fullscreen terminal, 110 columns or more), the panel asks for all the width Claude Code will give, which is 45% of the terminal; a wider terminal is what makes it wider. A width you dragged it to is kept (one width for every panel) and wins over the request, so drag it out again if it opens narrow.

**In the VS Code extension** the panel is drawn for that window: a plain `unigent` heading, the four tabs under it (the one shown is filled), rows in aligned columns that you click to open or fold, and every row listed, with the pane scrolling. The extension sends a panel no keys, so everything is done by clicking, and the hotkeys and the header described below are the terminal's.

The header is a block-letter `UNIGENT` title in rainbow colours (one line of plain letters in a narrow panel), with the running plugin version, how many projects wait for you (▲) and the time. In a terminal the wide title moves: a gradient slides across the letters and every 7 seconds fades into the next pattern (rainbow, sunset, ocean, neon, aurora), 6 or 7 colour steps a second. Only the title is repainted. It rests while the panel is closed or hidden or the terminal window is not focused (where the terminal does not report focus: after 5 minutes without a key or click in the panel). Set `UNIGENT_TITLE_ANIMATE=0` (for example in the `env` block of your Claude Code settings) for the still rainbow. Four tabs sit at the bottom and always stay in view: **Projects**, **Ledger** (the newest 50 rows), **Queue** and **Questions**. Each is a list with aligned columns. Every row is one line: text too long for its column is cut with `…` (the detail has it whole). A long list moves with the selection (`12-28 of 50` says where you are).

Projects has one row per project, closed to start with. A row with open sessions is marked `▸` and counts them (`2 tasks · 1 working`); a waiting one shows its question instead. Press Enter or `→`, or click, to list the project's tasks. A task row has a readable title (from the brief's Goal, else the result's Summary; a release is `Release <version>`), its state, how many agents it has and how many are working. A working or waiting task starts open, a finished one closed, and the panel remembers what you open or close. With a task row selected, `d` (or a click on the `[details]` marker in the footer) opens the task: its id, level, state, start and last update; the brief's Goal and Done when; the latest result's status and summary; a waiting question; and every session on it (subagents too) with its model, effort and state. Model and effort are read from each one's latest reply (`-` or `unknown` when not written there); an agent's own detail shows them too. `Esc` or `Backspace` goes back to the same row. Under a task are its agents, named by role only: `lead`, `researcher`, `verifier`, `designer`, `builder`, `planner` (`helper` for a general one). A helper always sits under the task it was started for. Any other Claude `session` open in the project's folder is listed beside the tasks. A row's note is words (a result summary, the last thing the agent said, the task's goal), never a command. Working rows have a green `●`. `←`, or the same press again, closes a row. A helper's state is read from the files Claude Code keeps beside its session, so one that is quiet for a long time can show as idle.

What needs you comes first:

- **▲ waiting** and **✕ failed** rows have a question or a failure for you.
- **● running** rows show what the agent is doing; **✓ done** rows are results from the last 24 hours, bold until you have opened them.
- Everything else follows, most recent first. The line above the tabs shows today's task count, how much is queued, and `cleanup`.

Press Enter on an agent row, a project with no open session, or a row of another tab, or click it, to open its detail in place of the list; Esc goes back to the same row. The main task session's row opens the project's detail, which shows its question, summary, next step, branch and what the registry knows (last task, base, level, task id, session, path), then `chat`, `peek` and, while running, `pause` (press twice). To answer a question, press Enter to go to the answer field (or click an option's letter to fill it), type, then Enter; it goes through `unigent reply`. Text that does not fit opens with `more ▸`.

- **chat** takes you to that agent's own session, so you talk to it directly. What happens depends on how the orchestrator runs:
  - **In a terminal:** the board asks first; `Open` hands this terminal to the agent (`claude attach`). Press **← then Esc** to return to the orchestrator. Do not pick "unigent" in the agent list (it is this window, so it reports "already open"), and do not use Ctrl+Z (it suspends instead of returning).
  - **As a background session** (shown through the agent view): `o: chat` switches to the agent at once (`claude attach`); press ← and pick unigent to come back. Only if that fails does a banner give the reason and tell you to press ← to open the agent list and pick the agent (its project name is copied).
  - If the handover fails, the same agent-list banner is shown (on Windows, for example). While Claude is busy replying, the `claude attach <id>` command is copied instead.
- **peek** shows the conversation inside the panel: the last 10 events, with the task brief folded and a box to send a one-line message. Lines marked `▸` (your messages, older results, agent messages) open in place; `▾ less` folds them back.

**Closing sessions.** A lead row's detail has `x: Close session`; the main task session's detail also has `f: Close finished sessions`. With a task row selected, the footer has `x: close all agents of this task` (`close task` in a narrow panel). Each asks `Close <session>? y / n` first, once for every session. A task's helpers belong to its lead session, so closing that closes them. Only unigent's own task sessions can be closed, never one that is working, waiting for input or paused (the detail says why), and "finished" means idle with a result of done or failed. Closing stops the session and keeps its conversation; worktrees and branches are left to `unigent cleanup`. A session Claude Code still lists but that has no process left cannot be stopped; closing it counts as done (`already stopped (stale entry)`). From a terminal: `unigent close <project> [session] [--finished]` (no session: list them; it does not ask).

Hotkeys (with the panel focused):

| Key | Does |
| --- | --- |
| `↑` `↓` or `k` `j` | move the selection (also `PgUp`, `PgDn`, `Home`, `End` and the wheel) |
| `Enter` | open the selected row, or show and hide what is under a project or task; in a detail with a question, go to the answer field |
| `→` `←` | open or close a project or task |
| `d` | with a task row selected: open the task's details |
| `Esc` | back: from a detail to the list, from peek to where you opened it |
| `p` `l` `u` `q` | Projects, Ledger, Queue, Questions (the underlined letter) |
| `o` | in a detail or peek: chat with that agent |
| `v` | in a detail: peek at that agent |
| `x`, `f` | `x`: close the session of a detail, or all agents of the selected task; `f`: in a detail, close the project's finished sessions (then `y` or `n`) |
| `s` | in a detail: pause a running project (press twice) |
| `c` | in a detail that needs a signed approval: copy the command |
| `b`, `Backspace` | back from a detail, the same as `Esc` |

While you type in an answer field, letters and Enter belong to the field; `Esc` still goes back and keeps your text.

The time at the top right refreshes the board when pressed; it also refreshes every few seconds.

The panel does not approve anything. With signed approval on, a high-risk step still needs `unigent approve`, run by you in your own terminal or with `!`; the panel only offers to copy that command. An answer typed in the panel is a relayed reply, not an approval.

**Another plugin in the way.** Only one plugin can hold a pane id or a command name. If another one holds the panel's pane (`unigent-live`) or took `/unigent` or `/agent` first, or the old local copy `unigent-board` is loaded, the panel prints one line naming that plugin, its folder and how to remove it. A plugin that only draws over the pane, without holding it, cannot be detected.

**Upgrading from the local copy.** If you ran the board as a local mod before it shipped in the plugin, both copies would register `/unigent`. Remove `CLAUDE_CODE_PLUGIN_DIRS` and `CLAUDE_CODE_PLUGIN_DIR_WATCH` from the `env` block of `~/.claude/settings.json` (if `CLAUDE_CODE_PLUGIN_DIRS` lists other folders too, remove only this one), delete `~/.claude/local-plugins/unigent-board`, and restart your sessions.

## How it is split

- **This plugin (public):** scripts, hooks, role subagents, templates, the orchestrator's rules (`templates/orchestrator.md`) and the commands. No data.
- **Your home folder (private):** `registry.md`, `ledger.md`, `briefs/`, `knowledge/`, `groups/`, `history/`, `prefs.md`. It holds project names and paths, so keep it in a private repo if you version it. At every session start the plugin copies its current rules into the home's `.unigent/` (no links, so it works the same on Windows), so plugin updates reach you on their own.

## Other tools: Antigravity, Codex and friends

A task can run on Claude Code (the default) or on the Antigravity CLI (`agy`): same briefs, task folder, ledger, `unigent status` and `unigent reply`. Choose it per task with `--tool agy` or a `Tool: agy` line in the brief. It sends the project's content to another vendor, so it is your decision each time; check the client's contract first. `unigent tools` shows what is installed and what each tool cannot do.

`unigent status` and the panel show the tool in its own Tool column on every row, apart from the level: `◆ Claude Code`, `↑ Antigravity`, or `? <name>` for one unigent does not know, with a count per tool above the list. Where the panel is too narrow for the names it shows the marks, named in that count line.

| | Claude Code | agy |
| --- | --- | --- |
| Levels and helpers | L0-L3, role subagents | L0-L2, no helpers |
| Live messaging, needs-input signal | yes | no: a question ends the turn, `reply` resumes the conversation |
| Auto-resume, usage tracking, `claude attach` | yes | no |
| Push | the task branch, when you ask | never; you run `unigent push` |
| Deploy and live-change tasks | on your word | refused: the guard cannot be enforced |

An `agy` task runs with git's network transports blocked, `gh` given no account, and a hook that allows only reading, editing and shell commands (no push, no MCP tools). That stops mistakes, not a session that sets out to get around it: a script that clears its own environment, or one that calls a service with credentials it finds, is not stopped.

A task moves between tools at a task boundary: `unigent dispatch <project> <level> <brief> --continue-task <task-id> --tool claude|agy` starts a new session in the same worktree, which reads `plan.md`, `progress.md`, `handoff.md` and the git history. A model's memory does not move; the files do.

Codex CLI, Cursor CLI and Grok Build are planned, not built. Any tool can still be run by hand: the task files under `.agent/tasks/<id>/` are plain Markdown.

## Changing the plugin

Test a change before publishing it:

```
cd ~/Developer/unigent-plugin          # your local checkout
bin/unigent dev-mode on                # Claude Code now runs this checkout, unpushed edits included
# edit, restart the orchestrator, try a small task on a sandbox project
bin/unigent dev-mode off               # back to the published GitHub version
```

Changes show after a restart of the session, or after `/reload-plugins` in it: a plugin from a local folder loads in place, with no version bump. Scripts run through `unigent` use the new files at once. `CLAUDE_CODE_PLUGIN_DIR_WATCH` does not help here, as it reloads `--plugin-dir` and skills-directory mods only. `unigent dev-mode status` names the folder, the branch and the commit being run.

To publish: raise `version` in `.claude-plugin/plugin.json`, commit, push, then `claude plugin update unigent@unigent`.

### See every change at once: a shared working branch

By default each task gets its own branch, so dev mode shows a change only after you merge it. With a shared working branch, the project's tasks all commit on one branch and dev mode runs that branch:

```
unigent reg set unigent-plugin Work dev   # any project name and branch name
unigent dev-mode on                       # runs the dev branch's worktree (created from the base branch if missing)
# restart the orchestrator session
unigent dev-mode off                      # back to the live version at any time
```

- Every task of the project runs in that one worktree (`.claude/worktrees/work-dev`, or wherever under `.claude/worktrees/` the branch already is), one after another. Each result still says what changed and names the branch.
- A dispatch is refused while the worktree has uncommitted files, and queued while the last session is paused or waiting for your answer.
- Cleanup never removes that worktree or branch (the worktree is `git worktree lock`ed). Task sessions cannot push the branch or release it.
- **Going live:** `unigent release <project>` (`--dry-run` to look first) fast-forwards the base branch from the working branch. It pushes nothing: push the base branch yourself, or ask the orchestrator to. It is refused while a task is working or when the base has commits the working branch lacks.
- The setting is kept in the unigent home (`projects/<project>/work-branch`), so switching to an older published copy does not lose it. A version without this feature ignores it and makes a branch per task.

The live board has its own checks: `claude plugin test .` (draws each view from invented data) and a type check:

```
bin/unigent typecheck    # one step, from your own shell: needs Node.js and a logged-in claude
```

It has Claude Code write its plugin API types to `.claude-plugin/types/` (by loading this folder once, with no model call; again after a Claude Code update), then runs `tsc -p panel` with a pinned TypeScript through `npx` (downloaded on first use). `tests/e2e.sh` runs the same check and fails without it.

Tests: `tests/e2e.sh` runs more than 100 end-to-end checks with a stub `claude` (setup, discovery, onboarding, dispatch caps and guards, hooks, the git guard, replies, push, cleanup). It writes to `$HOME`, so run it in a container or a throwaway home; the header shows both. Run `bin/unigent typecheck` once before it (a throwaway home cannot write the types) and keep `node` on its `PATH`. It refuses to start when `HOME` is your real home or the unigent home lies outside `HOME` (`tests/home-guard.sh`).

Design and rationale: `docs/spec.md`. How helpers are used and why: `docs/workflows.md`. Measuring whether the plan critic pays off: `docs/trial.md` and `unigent trial-report`.
