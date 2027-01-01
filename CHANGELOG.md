# Changelog

## 0.4.0 (2027-01-01)

A second agent tool (Antigravity CLI), a dashboard in the VS Code extension and a Tool column.

- **Tasks run on Claude Code or on the Antigravity CLI** (`agy`), through one adapter interface: `--tool agy` or a `Tool: agy` line in the brief. Claude Code stays the default; `unigent tools` shows what is installed and what each tool cannot do.
- **agy has limits.** L0-L2 without helpers, no live messaging, auto-resume or usage tracking; a question ends the turn and `unigent reply` resumes the conversation. It never pushes and takes no deploy or live-change task. Its guard stops mistakes, not a session that sets out to get around it. Not available in Git Bash on Windows.
- **A task can move between tools.** `--continue-task <task-id>` starts a new session, on either tool, in the same worktree and carries on from the task files.
- **The panel is a dashboard in the VS Code extension:** a plain title, filled tabs and aligned columns you click to open or fold. The terminal drawing is unchanged.
- **A Tool column on every dashboard surface** (`unigent status`, the panel's Projects and Questions, task details), apart from the level, with a count per tool. `status` wraps to a narrow terminal.
- **The repository holds only the plugin, its tests and its docs:** task records, proposed lessons, a superseded draft and a proposal are no longer in it.

## 0.3.6 (2026-12-30)

More than one session per project, task records kept out of git, proof of visible output, less token use and reliability fixes.

- **More than one working session per project** (opt-in: `project-slots` and `max-working` in your home; defaults unchanged). `pause`, `reply` and `dispatch --resume` take the session or task to act on.
- **Task records can stay out of git**: `unigent reg set <project> Records local`.
- **A git-ignored `CLAUDE.local.md` counts as a project's rules**; `unigent dispatch <project> L1 - --bootstrap --local` writes one.
- **Proof of output.** A task that changes something visible captures it: a PDF stays on your machine, `unigent pr` posts GIFs in one comment, and the result has a `Verify:` line. The brief's `Proof:` line or the home file `proof` controls it.
- **Live board:** notices are boxed and close with `×` or `Esc`; from a background orchestrator, `o: chat` switches to the agent directly and shows the manual steps only if that fails.

Faster status.

- `unigent status` does all its Python work in one process instead of starting one or more per project and session: on a fixture with 16 projects, 38 open sessions and 200 tasks, 4.3 s before and 0.65 s now, with the same output.

Less token use for the same work (design: `docs/spec.md`, "Token use").

- The orchestrator compacts at 150,000 tokens; the setting is added to an existing home only when missing.
- Task sessions compact at 250,000, keep 12,000 characters of command output and turn Claude Code's bundled skills off unless the brief names one.
- `unigent result <project> [task]` prints a result's report lines and the proof PDF path.
- Orchestrator rules: delegate longer investigations, stay quiet on a still-working notice, suggest `/compact` before long breaks, compact instructions; rare procedures moved to `.unigent/procedures.md`.
- The questions hook prints nothing when there is no new question.
- `unigent report --tokens [--since DATE]`: cost per orchestrator and task level.

Reliability fixes from an audit on 28 Dec 2026.

- A task whose branch has no commit of its own is no longer marked merged; wrong records correct themselves. Dispatch writes the start commit (`start.txt`).
- A rebased merge is recognised (`git cherry`, and merging it changes nothing; git 2.38+), by the merge check and by cleanup. A squash of several commits still is not.
- The watchdog survives a failed `claude agents` listing, and is told its task, so a stop is logged against the right one.
- Two dispatches at the same moment can no longer both pass the caps (lock and slot reservation).
- Cleanup removes a blocked session that has no process, unless its question is unanswered.
- A reused pid no longer blocks housekeeping.
- A missing setup command is named once on its own line in the dispatch output.
- `status` no longer waits for housekeeping; it prints each finished result with its time. Cleanup lists sessions once per run and reads merged branches in one call. Hooks skip the Python version probe once python3 has passed it.
- The end-to-end suite runs as parallel parts (`tests/e2e/`), still through `bash tests/e2e.sh`.

## 0.3.5 (2026-12-23)

- **Live board: agents grouped by task.** A project opens into its tasks, each with a readable title, its state and how many agents are working; agents under a task are named by role (`lead`, `builder`, `verifier`, …) and their notes are words, never commands.
- **Live board: task details.** With a task row selected, `d` or the footer's `[details]` shows its id, level, state, start and last update, the brief's Goal and Done when, the latest result, a waiting question and every session on it, subagents included. Each agent's model and effort are read from its latest reply (`-` or `unknown` when not written there). `Esc` or `Backspace` goes back.
- **Live board: one line per row, and all the width allowed.** Long names are cut with `…` so the columns stay aligned. The panel now asks for as much width as Claude Code gives (45% of the terminal); a width you dragged it to is still kept and wins.
- **Close task sessions.** `unigent close <project> [session] [--finished]`, and `x` or `f` in the live board, which asks y/n for every session. Only unigent's own task sessions, never one that is working, waiting for input or paused; the conversation, worktree and branch stay. A session still listed with no process left counts as already stopped instead of failing.
- **Animated title colours** in the live board (`UNIGENT_TITLE_ANIMATE=0` keeps them still).
- **Another plugin in the panel's place is named.** The panel says which plugin holds its pane or command, where it is and how to remove it. The pane is now `unigent-live`, so the old `unigent-board` local copy no longer draws over it.
- **One shared working branch per project** (opt-in: `unigent reg set <project> Work dev`). Every task commits on it in one persistent worktree, dev mode runs that branch, and `unigent release <project>` fast-forwards the base branch from it locally; `--dry-run` looks first, nothing is pushed.
- **Personal preferences** (`unigent prefs`, kept in `prefs.md` in your home): `push` and `pr` select or check the preferred git-host account per project, group or remote owner, and push nothing when they cannot.
- **Auto-resume covers sleep and cut-off replies.** A new StopFailure hook catches API errors, a retry missed during sleep runs on wake, and an error that will not be retried marks the project `failed`.
- **`status` no longer hangs, and the watchdog spares working subagents.** Merge checks and cleanup run detached and `status` says what it skipped; a session the watchdog does stop leaves an interim `result.md`.
- **`unigent typecheck`** type-checks the live board (needs Node.js and a logged-in `claude`).

## 0.3.4 (2026-12-22)

- **Live board: aligned lists, padding and a 100-column dock.** The panel is padded on every side. Docked beside the chat it asks for 100 columns (a wider terminal is what makes it wider; a width you dragged it to still wins). The board is now aligned lists with a selection: Enter opens a row, Esc goes back, and long text is cut with `…`. The tab row stays pinned at the bottom. Tabs are now **Projects**, **Ledger**, **Queue** and **Questions**; Agents and Registry are removed.
- **Projects fold out into an indented agent tree.** Enter or `→` on a project lists its agents (the lead, helpers and other sessions) with their state, indented under the project; `←` closes it.
- **Readable dark highlight.** The selected row and the open tab stay readable on a dark highlight.
- **The old `unigent-board` local plugin is no longer needed.** The panel ships in the plugin; remove the local copy as README "Live board" describes.

## 0.3.3

- **Live board: minimal redesign.** One line per project (glyph, name, activity, age), no section headers, borders, levels or hotkey numbers. Click a row to expand it (one at a time): summary, next step, branch, then `chat`, `peek` and, while running, `pause`. Questions are capped with `more ▸`, options are listed one per line, idle projects fold into `N idle ▸`, and the chat view shows the last 10 events with the brief folded. The board has a block-letter `unigent` title with the running plugin version. In the chat view your messages, older results and agent messages open in place (`▸`, `▾ less`). The message box there is boxed, and names and inputs line up. Hotkeys are now `o`, `p` and `b`.

## 0.3.2

- **Live board: the plugin's panel is now the only copy.** `open ⤢` first shows how to come back (← then Esc) and hands over the terminal on `Open now`. When the orchestrator itself runs as a background session there is no terminal to hand over, so it shows how to switch through the agent list instead (also shown if the handover fails). Buttons answer at once and do their work in the background. Agent and other sessions only register `/unigent` and `/agent` and start polling on first use. Upgrading from a local copy: see README "Live board".

## 0.3.1

- **Live board: open an agent in the main chat.** `open ⤢` on a board row or a needs-you card (number hotkeys on the rows), and `⤢ Open in main chat (o)` in the chat view, run `claude attach <id>` in this terminal; ← then Esc returns to the orchestrator. If it cannot be opened, the attach command is copied and a toast says why. `watch ▸` shows the conversation in the panel. The message box there is now a "quick message" that no longer takes focus, a line under the conversation says what you last sent and when it was delivered, and only failed sends are echoed.

## 0.3.0

- **Live board**: a panel beside the chat, shipped in the plugin as a Claude Code mod (`panel/`, loaded through `modules` in `hooks/hooks.json`). `/unigent` opens it, `/agent <project>` opens one agent's chat. It shows who needs you, what is running, what is ready to review; you can answer, message, pause and clean up from it. It finds your home as the scripts do (`$UNIGENT_HOME` or `~/.config/unigent/home`) and runs the plugin's own `bin/unigent`. It opens and refreshes by itself only in the orchestrator session. Without a home it says to run `/unigent:setup`. Approvals still need `unigent approve`. README "Live board".

- **Signed approval for high-risk steps** (home file `approval`, `signed` or `off`; default `off`, so nothing changes without it). `unigent approve <project|task> ["note"]`, run by the owner in their own terminal or with `!`, writes an HMAC-signed record (per-home key in `.unigent/approval.key`, mode 600, never printed) to the task folder; `unigent approve --verify <task folder>` and `--list` check it. With `signed`, task sessions accept a high-risk step only on that record and still refuse relayed text, naming the exact command for the owner. The orchestrator rules forbid running it; a guard hook denies `unigent approve`, `approve.py` and approval-key reads in the orchestrator and in task sessions. Threat note in `docs/spec.md`.

- **Worktree setup finds tools outside the default PATH.** Setup and test commands now get the normal PATH first, then the owner's login-shell PATH (captured once, cached per home for 24 h, never from project files), then existing user-local dirs (`~/.local/bin`, `~/.cargo/bin`, `~/.volta/bin`, pyenv shims, pnpm home, `~/.bun/bin`, `~/go/bin`). Append-only; `off` in the home file `setup-path` restores today's PATH. A still-missing command is named with a fix (`corepack enable` for pnpm/yarn, or a `setup: PATH=... <command>` line) in `setup.log`, the dispatch line and the session prompt.
- **Finished sessions no longer block new work.** A session whose result says done or failed and that is still open and idle is reused at once instead of after 5 idle minutes; a follow-up on that project starts immediately. `reuse-idle-minutes` is now optional: put a number there to keep a wait (a set value behaves as before). Working, waiting and paused sessions are never stopped. Stopping a session also stops processes it started (dev servers); dispatch prints the long-running ones it can see (command name and id, never arguments) and the README says so.
- **`l3-slots`** in the home (default `1`, as before): `2` lets a second L3 task run beside the first on a different project. The total working cap of 2 still applies.
- **Auto-resume after transient network errors** (home file `auto-resume`, default on; `auto-resume-delays`, default `1 3 10` minutes). A task session whose last turn ends on an API or network error (ENOTFOUND, connection reset, "response stopped arriving", 5xx, overloaded), not on a result or a question, is continued by a detached worker with a labelled orchestrator note, after the backoff, at most 3 attempts per task. Detected from the Stop hook and, as a fallback, by `unigent status` reading the transcript's last turn. Each attempt is a ledger row (`auto-resume`, `auto-resume-failed`, `auto-resume-skipped`); after the last the project is `failed`, `auto-resume-gave-up` is recorded and the owner is notified once. Never for a paused session, one waiting for the owner, one with a result, or once the time budget is spent or usage mode is red/freeze. `off` in `auto-resume` keeps today's behaviour exactly. New `unigent autoresume` entry point for the worker.

- **Light checks for small changes**: a brief line `Checks: light | full` (default full, nothing changes without it). Light tells the session to run a build or syntax check plus one targeted check of the changed behaviour, and no full screenshot sets, Lighthouse or multi-format regeneration unless the change touches them. `unigent reply <project> "<answer>" --checks light` carries the same request on a follow-up. The orchestrator rules say to use it for content edits, copy or time swaps and single-asset additions, and to keep live and high-risk changes on full. A value other than light or full in the brief is refused; the ledger tags light tasks `checks=light`.

- **Live changes are tracked after merge.** The brief and result templates ask "takes effect on the first deploy with no manual steps (caches, migrations, settings)?". `unigent status` notices merged task branches (before cleanup deletes them), and lists merged tasks marked `Live change: yes` as "merged, not confirmed" until the owner runs `unigent confirm <task>`. It shows the build run for the merge commit where the host exposes one (`gh run list` for GitHub Actions, `az pipelines runs list` for Azure Pipelines, `glab api` for GitLab CI), otherwise "unknown". How to check the app itself comes from the task's `handoff.md`, never from the plugin. A squash or rebase merge is not seen as merged (as with cleanup); `unigent confirm` still works.
- **After-merge hook point**: an executable `hooks/after-merge` in the home runs once per merged task with the task id, project, branch, pull request id (or `-`) and the result.md path (also as `UNIGENT_*` environment variables). Ships with none; a missing or failing hook never breaks status (60 s limit; ledger row `after-merge`, output in `history/after-merge.log`). `unigent pr` records the pull request id in the task folder.
- **`unigent lessons [--dry-run]`**: reads `knowledge/inbox.md`, removes duplicates, groups by group and project and writes drafts under `knowledge/proposals/<date>/`: `project-<name>.md` (a draft change to that project's instructions), `pattern-<slug>.md` (a lesson seen in two or more ungrouped projects, or marked `general:`) and `group-<group>.md`. Lessons from a group's projects never become global patterns. Nothing is applied; handled items are marked `[x]`.
- **`unigent report [--since DATE]`**: from the ledger and inbox only: tasks per day and level, time to result, outcomes, queue reasons, follow-up rounds, pushes, pull requests, merges, unreviewed lessons, and suggestions when a pattern is clear (many "project busy" queues, conflicting pull requests, a large inbox). No content. `unigent pr` now writes a `pr-conflict` ledger row when a pull request does not merge cleanly.
- **Shorter reports**: the orchestrator reports in 5 lines (`<project> · <task> · done | needs input | failed`, `Changed:`, `Checks:`, `Decide:`, `Next:`). result.md: Summary at most 2 sentences, Evidence at most 3 lines, Open questions only real decisions; reasoning goes to handoff.md, read only on request. Parsers of result.md are unchanged and tested with the short form.
- **Worktree setup commands per project** (opt-in): `unigent onboard --setup <project> [--setup-cmd C] [--test-cmd C] [--runner R] [--store home|project] [--apply]` proposes install and env-sync commands from lockfiles (npm, pnpm, yarn, bun, composer, uv, poetry, requirements, with a note on editable installs) and saves them on confirmation: in the home (default) or in `.unigent/project.conf` for teammates, pinned by a hash so a later commit cannot change what runs. Dispatch runs them in each new task worktree before the session starts (240 s total, `UNIGENT_SETUP_TIMEOUT`), logs to `setup.log` in the task folder with secrets masked, and tells the session about a failure instead of aborting. `copy:` lines never copy `.env*`, keys or credentials unless the home config says `copy-secrets: yes`; Claude Code's `.worktreeinclude` is documented for placeholder config.
- **Known-test-failure baselines**: `unigent baseline record|diff|status`. The first task on a base commit records the failing test ids into `baselines/<project>/<commit>.json`; later sessions report only new failures. Extractors for pytest, vitest/jest, phpunit/pest and go test; plain fallback (exit code and last lines). Task prompts explain the commands when a test command is configured. `baselines/` is added to the home `.gitignore`, including existing homes. Projects with no config behave exactly as before.
- **`unigent dispatch ... --attach <file>`** (repeatable): copies screenshots, logs or PDFs into the task folder's `context/`, and the brief and prompt the session reads list them. A missing file, a folder or a file over 25 MB (`UNIGENT_ATTACH_MAX_MB`) is refused before anything is written. The orchestrator rules say to copy a file the owner sends into the home's `attachments/` folder at once, because temp screenshot folders are cleaned quickly, then pass it with `--attach`.
- **Finished idle sessions are reused** instead of lingering (setting `session-reuse` in the home, default on; `reuse-idle-minutes`, default 5): a new task for a project whose session wrote a done result and is still open and idle stops that session (its conversation is kept) and starts the new task, and the ledger records `reused`. Before the idle time is up the task is queued as "project busy". A brief with `Fixes: <that session's task id>` continues the session in place instead. A session that is working, waiting for input or paused is never stopped. Put `off` in `session-reuse` to keep today's behaviour.
- **Orchestrator rules**: say what you are waiting for and roughly how long; name the exact element back before dispatching an ambiguous UI request; branch and pull request targets come from the registry.
- **`unigent pr <project> [branch] [--dry-run] [--title T] [--body-file F]`**: pushes the task branch and opens a pull request into the project's `Base`, on any git host. The host adapter is chosen from the remote URL (GitHub and GitHub Enterprise: `gh`; Azure DevOps: `az repos`; GitLab: `glab`); with no CLI or an unknown host it pushes and prints the web link. Title and description come from `result.md`/`handoff.md` unless overridden; no attribution is added or removed. An existing open PR is reported, not duplicated; the merge status or the conflicting files are reported after creating. Never forces, refuses shared branches. New `/unigent:pr` command. Task sessions now merge `origin/<base>` into their branch before writing the result.
- **A target ("base") branch per project**: new `Base` registry column (unset = the remote's default branch, so nothing changes for existing registries; they gain the column on their next write). `unigent reg set <project> Base develop` sets it. Dispatch now creates the task worktree itself from `origin/<base>` after a fetch (local `<base>` with a warning when there is no remote) and starts the session in it with `claude --bg --worktree <task-id>`, because `worktree.baseRef` takes only `fresh` or `head`. Local commits on `<base>` that origin lacks are still included, with the same warning. Cleanup treats a task branch as merged when it is in `origin/<base>` (local `<base>` with no remote), not when it is in the main checkout's current branch, and its output says which ref and why. `unigent push` prints the base as the pull-request target. Onboarding proposes a `dev`/`develop`-style branch when the remote has one and recent merges target it, asks once, and keeps the default when non-interactive (`--base <branch>` sets it directly).
- **Finished sessions no longer linger**: when a session's `result.md` says done and has been quiet for two minutes, the watchdog (for a result written after it started) marks the project idle, writes the missing `finished` ledger row and ends. A session the registry calls idle takes no slot in the caps or the one-per-project check. A `needs input` result is still left waiting.
- **The e2e suite refuses to touch a real home**: `tests/home-guard.sh` fails fast when `HOME` is the account's real home or the unigent home lies outside `HOME`.

- **Task branches start from the local default branch**: sessions run with `worktree.baseRef=head`, the prompt makes them check `git merge-base --is-ancestor <default> HEAD` right after entering the worktree and stop if it fails, and dispatch warns when the local default branch is ahead of its upstream. Before, a worktree cut from origin's copy could miss unpushed commits, such as a live URL fix.
- **Finished results are no longer shown as questions**: `unigent questions` and the UserPromptSubmit hook skip `Status: done` results whatever state the session is listed in. A `Status: needs input` result shows its `Question:` block, or its summary when it has none.
- **Usage readings that cannot be true are unknown**: a missing snapshot time, a percentage outside 0-100, and a reset time that is missing, past or more than 8 days ahead are rejected, so `resets in 94939d` can no longer appear. A stale snapshot reads `usage: unknown (snapshot from <time>, stale)`. README and `usage.py` explain that `unigent usage --install` is what records the snapshot.
- **Risky L0 tasks get a better model**: an L0 brief with `Live change: yes`, or ssh, deploy, migrate or production in its text, runs on sonnet at medium effort instead of haiku at low. `--model` and `--effort` still win.
- **`unigent pause <project>`**: stops the live session on purpose and records `Status=paused` and the time (new `Paused` registry column; existing registries gain it on their next write). Status, the Stop hook and cleanup treat it as expected, paused sessions take no slot in the caps or the one-per-project check, and `dispatch --resume` within the hour continues it.
- **Tests stay quiet**: `tests/e2e.sh` sets `UNIGENT_NOTIFY=off`, stubs the desktop notifiers and checks that none was called.

- **Cleanup keeps unmerged work**: the merge is checked before `claude rm`, which removes a worktree as soon as its commits are pushed, merged or not. A session is also kept when its worktree has untracked files, when its worktree is not recorded and an unmerged one exists (so it can wait for an unrelated branch to be merged), and while the registry says it is working or waiting for the owner.
- **Only task sessions use a slot**: the orchestrator's own background session no longer counts toward the two working sessions, and neither do sessions waiting on a prompt. `unigent status` and `dev-mode` use the same count.
- **The L3 cap works**: a second L3 task is queued while one is working. The check read the state column instead of the name, so it never matched.
- **The registry tells the truth**: a lead that ends its turn while a subagent runs stays `working` (the Stop hook reads `background_tasks`) and sends no false "waiting for you" notification. Only permission and elicitation prompts count as waiting, so an idle notice no longer reopens a finished task. A session that Claude Code no longer lists becomes `stopped`, or `idle` if it left a result; a failed `claude agents` call changes nothing.
- **Briefs and handoffs ask for what went wrong before**: `Live change` and `Time check` in the task brief, deploy steps (command, smoke test with a full-size request, rollback, limits) in the handoff. The orchestrator reports an idle notice only when it brings a new result or question.
- **One named helper at L2**: the brief's `Helper: none | plan | diff | research` line decides it, and dispatch puts that helper's rules in the session prompt. `plan` is new: `unigent:verifier` criticises `plan.md` before the build, at most 10 issues and two rounds, and the lead records the outcome in `critique.md`. A helper below L2 is refused.
- **The last handoff travels along**: a fresh task at L1 or above gets the project's previous `handoff.md` in its context folder.
- **High-risk plans go to the owner**: sessions stop after the plan when the work touches production, data migrations, authentication or billing.
- **Trial tooling**: `unigent trial-report [--since DATE]` compares tasks that had a plan critic with control tasks (critic hits, time to done, owner questions, rework within 7 days, usage trend) and applies the keep/drop rule. Briefs take `Fixes: <task-id>` and `Trial: control`. The ledger gains `tags` and `critique` rows, and `usage-log.csv` in the home folder records usage percentages at dispatch and finish. Guide: `docs/trial.md`.
- **Proposed patterns** for the owner to review: `docs/patterns-proposed.md`.

## 0.2.4

- **Standard task branch names**: sessions rename their worktree branch to `feature/<slug>`, `fix/<slug>`, `chore/<slug>` or `docs/<slug>` (suffix `-2` if taken) instead of Claude Code's `worktree-<name>`, and record it in `branch.txt` in the task folder (the Stop hook fills it in from the worktree if the session forgot). Cleanup now recognises unigent's branches by those records, so it never touches an unrecorded branch even if it starts with `feature/`; old `worktree-*` branches are still cleaned. `unigent push` falls back to the recorded branch.

## 0.2.3

- **Daily cap is an owner setting**: put a number in `daily-cap` in the home folder to change the 6-tasks-a-day limit at L1 and above (missing or not a number means 6). The queue message shows the count and the cap. The orchestrator never changes it.

## 0.2.2

- **Follow-ups go to the live session**: `unigent dispatch --resume` on a session whose process is still alive and idle no longer forks a copy (which left the original holding its worktree lock). It copies the brief into the task folder and exits 3 with the message to send in place; `unigent dispatch --sent <project> <level>` records it and restarts the time budget. `UNIGENT_RESUME_RESTART=1` keeps the old stop-and-resume path. Orchestrator rules updated.
- **One watchdog per project**: a new watchdog (dispatch, reply, follow-up) retires the older ones, which used to stop a session on the first budget counted from the original dispatch, minutes after a follow-up restarted it.

## 0.2.0

- **One `unigent` command** on the Bash tool's PATH (the plugin's `bin/`), used by the orchestrator, the slash commands and the docs. No more `scripts/` links in the home folder.
- **Cross-platform**: macOS, Linux, WSL and Windows with Git for Windows. Python is found as `python3`, `python` or `py -3`; desktop notifications use osascript, notify-send or a PowerShell balloon; paths are stored in a form bash and Python both read (`C:/Users/...` on Windows) and compared case-insensitively there; LF line endings are pinned in `.gitattributes`.
- **Home sync instead of symlinks**: a SessionStart hook copies the orchestrator rules into `<home>/.unigent/`, writes `<home>/start`, merges new permission rules, and migrates 0.1 homes.
- **Questions without dialogs**: task sessions cannot use AskUserQuestion; they end their turn with `Status: needs input` and a `Question:` block. `unigent reply` continues the session in place (same ID) instead of stopping and copying it.
- **Native finish notices**: after dispatching, the orchestrator subscribes with `SendMessage(notify_when_idle)`; the polling watcher is the fallback.
- **Usage guard**: `unigent usage --install` makes the status line record Claude Code's `rate_limits` (keeping any status line you had). Dispatch applies the stricter of your set mode and real usage: 80% of the 5-hour or weekly limit is amber, 95% is red.
- **Git guard hook** in every task session: denies force pushes, delete and `+` refspecs, `--mirror/--all/--tags`, pushes to shared branches (also a bare push from one), `gh pr merge` and `gh repo delete`.
- **Secret scrubbing** in turn logs, the registry summary and the lessons inbox.
- Review fixes: usage tap install is idempotent and never calls itself; portable registry locking (Windows has no fcntl); LF-only writes; guard catches bundled flags (-uf), HEAD/@, wrappers (bash -c, timeout, env, subshells, $(...)), case variants, and ignores heredoc bodies; session lists survive folder names with spaces; in-place replies get a time budget (`unigent reply --sent`); Windows-native roots, start and home checks; GNU-compatible mktemp; setup on a machine without ~/.claude.
- Watchdog tells a session that is idle after its last turn from one that is over budget; results with markdown in the `Status:` line are recognized.

## 0.1.x

First plugin release: orchestrator rules, dispatch with escalation levels and caps, registry and ledger, hooks, role subagents, onboarding with dormant projects and multi-repo workspaces, push on request, dev mode.
