# unigent Orchestrator: Spec

Dec 10, 2026 · @Gaurav

## Purpose and goals

A single global orchestrator, run from a folder called unigent, takes the owner's work requests, hands each to a Claude Code session scoped to the right project, and reports back, while staying free to chat.

**Goals**

- One entry point: the owner talks only to the orchestrator.
- Per-project context: every project keeps its own CLAUDE.md and memory, and project work runs inside that project's folder.
- Reuse: an unfinished task continues its session if it was active within about an hour, otherwise a new session starts from the task workspace, and project continuity comes from files.
- Always available: the orchestrator never blocks on project work.
- Accumulating knowledge: reviewed skills, patterns and lessons live in unigent and are available to every project session.
- Visibility: running and finished work shows up in VS Code for that project.

**Non-goals**

- Agent teams, which are experimental and have known limits around session resumption.
- Pushes, deploys or deletions without the owner's approval.
- Agents writing to the shared knowledge base unreviewed.
- Replacing project CLAUDE.md files. The orchestrator holds routing rules only.

## Requirements

Ten requirements came from the owner. R4 needs design, R7 is unverified, and R3, R6, R8 and R9 are assumed until their tests pass.

| ID | Requirement | Status |
| --- | --- | --- |
| R1 | A folder named unigent where the global orchestrator always runs | Supported |
| R2 | Each project has its own CLAUDE.md with project detail | Supported |
| R3 | The orchestrator creates an agent for a new project or reuses the existing one | Assumed: background sessions plus a registry (T1, T7) |
| R4 | Skills, patterns and knowledge accumulate in unigent and are reusable by project agents | Needs design: reviewed promotion loop (see Persistence) |
| R5 | The orchestrator only orchestrates, stays available for chat, and reports on completion | Supported |
| R6 | Conversation history is deposited in the folder | Assumed: hooks (T4) |
| R7 | Next day, opening a project in VS Code shows its agent session in the conversation list and shows when it is actively working | Unverified: needs the test in Validation |
| R8 | MCP servers can be toggled per agent, including servers that are off in the orchestrator | Documented for inline definitions; unproven until T6 |
| R9 | Each project session is the lead for its tasks and escalates to role subagents (researcher, verifier, builder, designer) only when justified; see the escalation ladder | Assumed: see Escalation ladder (T9 to T11) |
| R10 | Token use stays inside the plan's session and weekly limits | Supported by design; needs calibration (see Usage control) |

## Architecture

The orchestrator holds routing state and nothing else; each project session does the work in its own folder with its own context.

| Component | Responsibility | Where it runs |
| --- | --- | --- |
| Orchestrator | Receives requests, picks the project, writes the brief, dispatches, summarizes results | Interactive Claude Code session in unigent |
| Registry | Maps each project to its path, status, session IDs and last result | registry.md in unigent |
| Dispatcher scripts | Start, resume and poll background sessions | scripts/ in unigent |
| Project sessions | Do the work as one agent by default, escalating to helpers only when justified, using the project's CLAUDE.md, memory and MCP config | Background sessions whose working folder is the project |
| Knowledge base | Reviewed patterns and cross-project skills | knowledge/ and .claude/skills/ in unigent |
| Hooks | Log each turn, archive transcripts, notify on completion | User-level settings, with scripts stored in unigent |

Design rule: keep project folders outside unigent. CLAUDE.md files in parent directories load at launch, so a project nested under unigent would inherit the orchestrator's instructions.

&#91;embedded content: architecture · orchestrator, 3 project sessions, hooks\]

The owner talks to the orchestrator, which dispatches one background session per project, while hooks record what every session does.

## Folder structure

unigent holds routing rules, state, scripts and reviewed knowledge. Raw history is gitignored.

```
unigent/
  CLAUDE.md               orchestrator rules, under 200 lines
  registry.md             project -> path, status, session IDs
  usage-mode              green, amber, red or freeze (set by the owner)
  prefs.md                the owner's personal preferences (see "Personal preferences")
  ledger.md               one row per task: level, model, times, outcome
  queue.md                refused or waiting tasks
  groups/<group>/         group CLAUDE.md, skills and notes (client, community, personal)
  .claude/
    settings.json         orchestrator permissions
    agents/               master role definitions: researcher, verifier, builder, designer (L2 and L3 only); the lead is the project session itself
    skills/               promoted cross-project skills (curated)
  scripts/
    dispatch.sh           cd <project> and run claude --model <model> --bg
    status.sh             claude agents --json into registry
    watchdog.sh           stops sessions past their wall-clock budget
    install-roles.sh      installs role files when no session is running
    sync-groups.sh        copies group rules and skills into projects
    hooks/                log-turn.sh, archive-transcript.sh, notify.sh
  knowledge/
    patterns/             reviewed, dated lessons
    inbox.md              agent proposals awaiting review
  projects/
    <name>/log.md         per-project turn summaries
  history/                raw transcripts, gitignored
  templates/
    task-brief.md
    task-result.md
    handoff.md
```

**Registry columns**

| Column | Meaning |
| --- | --- |
| Project | Short name used in requests |
| Path | Absolute path to the project folder |
| Status | idle, working, needs-input, failed, stopped or queued |
| Session | Short ID of the latest background session |
| Last task | One line, from the result file |
| Updated | Date of the last change |
| Task ID | Folder name under .agent/tasks/ for the latest task |
| Level | L0 to L3, chosen at dispatch |
| Group | The client, community or personal group, or none |
| Tool | The agent tool of the latest session: claude (default) or agy |
| Paused | When the session was paused on purpose, or `-` |
| Base | The project's target ("base") branch: where task branches start and what they are merged into. `-` (unset) means the remote's default branch. Set with `unigent reg set <project> Base <branch>` |
| Records | `commit` (default): task records are committed with the work. `local`: they stay out of git, for a shared repository (see Repository setup). Read and set like a column, stored in `projects/<name>/records` |
| Work | Optional shared working branch (see "Shared working branch" under dispatch). Read and set like a column (`unigent reg set <project> Work <branch>`, `-` turns it off) but stored in `projects/<name>/work-branch`, because an older copy of unigent rewrites the table with its own columns |

The registry holds no credentials, tokens or client data.

**Personal preferences**

Anything that belongs to one person, not to unigent, lives in `prefs.md` in their home. The plugin ships no file and no defaults; `unigent prefs set` creates it. One preference per line, `#` starts a comment:

```
gh-account owner=<owner>: work-account
gh-account group=<group>: work-account
gh-account project=<project>: personal-account
```

`unigent prefs [show]`, `unigent prefs set <key> <scope>=<name> <value>`, `unigent prefs unset <key> <scope>=<name>`, `unigent prefs path`. The orchestrator records a preference the owner states here, never in plugin code. Values are account names, never tokens (credential-shaped values are refused).

The first keys are the git-host accounts: `gh-account` (GitHub and GitHub Enterprise), `glab-account` (GitLab), `az-account` (Azure DevOps; the name `az account show` reports). The most specific scope wins: `project`, then the registry `group`, then `owner`, the owner of the remote repository (GitHub user or organisation, GitLab top group, Azure DevOps organisation).

`unigent push` and `unigent pr` apply the preference for the remote's host before they fetch or push, and print which account they used. With no preference they do nothing extra; `--dry-run` only reports the account.

- `gh`: switches the active account with `gh auth switch` if needed, then reads it back. The switch stays. For an HTTPS remote, fetch and push use gh's credential helper, so git cannot pick another stored login.
- `glab`, `az`: compare the signed-in account and, if it differs, stop and say how to sign in. They do not switch.
- Stops without pushing when: the account is not signed in; the CLI is missing; a token variable overrides it (`GH_TOKEN`, `GITHUB_TOKEN`, `GH_ENTERPRISE_TOKEN`, `GITHUB_ENTERPRISE_TOKEN`, `AZURE_DEVOPS_EXT_PAT`); the remote URL carries its own credentials; the host is unknown (an SSH host alias, for example) but an account preference matches; or an account line in `prefs.md` cannot be understood.

Limits: over SSH git uses the SSH key, whatever the CLI account, and `glab`/`az` do not control git's HTTPS login; the command prints a note in both cases. A token stored with `az devops login` cannot be detected. The account is global to the machine's CLI, so another program can change it between the check and the push.

## Repository setup

The folder is named `unigent`, lives at `~/Developer/unigent` as a sibling of the project folders, and is a private GitHub repository. It holds client names and project paths, so it is never public and never shared beyond the owner.

Before the first commit, the repository's `.gitignore` contains:

```text
history/
projects/*/log.md
usage-mode
queue.md
.env
.env.*
*.local.*
.claude/settings.local.json
```

- The registry, ledger, knowledge and groups folders are committed only after a review for credentials, personal data and client data.
- Task records (`.agent/tasks/<id>/`) are committed with the work in each project, so a fresh clone has its context. They hold no credentials or client data.
- A project that other people share can opt out with `unigent reg set <project> Records local`. Dispatch then tells the session not to commit task files, task-only docs or ignore and lint tweaks, and adds a marked `.agent/` entry to the clone's `info/exclude` (never `.gitignore`; removed again on `commit`). The session still writes to `.agent/tasks/<id>/` in its worktree, because its file tools cannot write into the git common dir; the hooks copy the whole folder to the task home, where status, cleanup and the panel read it. The session guard refuses a `git add` or `git commit` that would put an added or changed file under `.agent/` into a commit.
- If a sanitized, generic part (role files, templates, skills) is shared later, it goes in a separate repository, for example `unigent-template`, never this one.

### Proof of output

A change a person can see is captured once, at the end of its task, so that a person looks at it before merging. Dispatch turns the brief's `Proof:` line and the home file `proof` into one paragraph of the prompt; the session decides in `auto` whether its diff is visible. Files and `manifest.json` go to `.agent/tasks/<id>/proof/`, which `info/exclude` hides in both `Records` modes and the guard refuses to commit; the hooks and cleanup copy it to the task home. `unigent proof build` makes the PDF (for the owner only) and the GIFs. `unigent pr` finds the newest task of the branch that has a manifest, checks every entry (plain files in that folder, matching content, size limits), and keeps one comment per pull request, replacing only its own. A capture older than the branch tip says so. Failures never fail `unigent pr`.

### Project rules and onboarding

A project is ready when it has `CLAUDE.md`, `AGENTS.md` or `CLAUDE.local.md`, its own or in a workspace folder directly above it that is not a repository. Without one it is registered `dormant` and dispatch refuses it. A `CLAUDE.local.md` that holds only unigent's group `@import` line does not count, since unigent writes that line itself.

`CLAUDE.local.md` is for an owner who keeps everything out of git. It exists only in the main checkout, never in a task worktree, but the worktrees sit under the project (`<repo>/.claude/worktrees/<task>`) and Claude Code loads the `CLAUDE.local.md` of parent folders, so a task session reads it (checked on Claude Code 2.1.358, for the repository root and a workspace parent). When it is the only rules file, dispatch also names its path in the prompt and hides it through `info/exclude`.

`dispatch --bootstrap` writes `CLAUDE.md` to be reviewed and merged. `--bootstrap --local`, automatic for a `Records local` project, writes `CLAUDE.local.md` instead: the session writes it in its worktree, the hooks copy it to the project root (never over text the owner put there or changed), and the project stays `dormant` until the owner has read it and run `unigent onboard --activate`.

## Project groups

Projects live in different places and fall into categories: a client, the community, personal work. Each project belongs to exactly one group, or to none for a one-off project, recorded in a new registry column. A group holds what its projects share, so a client's design skill is written once and only that client's projects see it.

| Layer | Lives in | Holds | Loaded for |
| --- | --- | --- | --- |
| Global | unigent | Cross-group patterns and skills that have been reviewed and sanitized | Every project |
| Group | `unigent/groups/<group>/` | Group CLAUDE.md (conventions, tone, design rules), group skills, group notes | Only projects in that group |
| Project | The project's own folder | The project's CLAUDE.md, memory and MCP config | That project |

Precedence is project over group over global. A group's CLAUDE.md is imported from the project's CLAUDE.md by one line, and group skills are delivered to each project by the onboarding script, so projects can sit anywhere on disk.

**Why it helps:** only the relevant skills load for a task, so descriptions from other clients' skills never spend tokens in that session. Shared client rules stay consistent across that client's projects.

**Hard rules**

- Client isolation: nothing learned in one client group is promoted to global or to another group unless the owner approves a sanitized version. Names, data and credentials never cross groups.
- Credentials and MCP servers are configured per group or per project, never globally, so a client's tools are not on in an unrelated session.
- One level only: a project has one group. Cross-cutting needs such as community plus personal are handled by promoting a skill to global, not by tags.
- Group assets are edited only in unigent and re-synced to projects when no session is running. Edits are never made inside a project copy, which would drift.
- A group is created when a second project needs the same rules, not before. A single project keeps everything in its own CLAUDE.md.

**Delivery to projects.** The preferred route is one plugin per group, enabled in each project's settings, if testing confirms project-level plugin enabling works across folders (T16). The fallback is a sync script that copies group skills into each project's `.claude/skills/` and keeps them out of git. The dispatch step reads the registry's group column and starts the session in the project folder as before.

The orchestrator keeps only the registry, with group names, and routing state. It does not read group knowledge. Group notes are read by the session that works in that group.

Global skills and patterns reach projects outside unigent in the same way: skills through the sync script and knowledge files through --add-dir, both covered by T5 and T16. Antigravity is not known to read Claude plugins (to be confirmed in T16), so for any project that may be worked on in Antigravity, the sync script is required. It writes group rules into the project's AGENTS.md and group skills into both skill folders.

## Dispatch mechanism

Project work runs as background sessions (`claude --bg`) started inside the project folder. Subagents are kept for short helpers inside one session.

| Option | Working folder | Project CLAUDE.md | Own conversation in VS Code | Fit |
| --- | --- | --- | --- | --- |
| Subagent (Agent tool) | The orchestrator's, unigent | Loads on demand, once it reads files in the project | No; visible through /tasks in the parent session | Short helpers, verifiers |
| Background session (claude --bg) | The project folder | Yes, at launch | Expected, not yet verified | Project work |
| Agent teams | Varies | Varies | Not assessed | Out of scope: experimental |

**Dispatch flow**

1. The orchestrator reads registry.md and matches the request to a project. An unknown project is added only after the owner confirms its path.
2. It writes a task brief from the template.
3. New task: `cd <path> && claude --bg --model <model> --name "<project>-<task>" "<brief>"`.
4. Continuing earlier work: `claude --resume <session-id> --bg "<brief>"`.
5. It records the short ID, sets the status to working, and tells the owner the task is dispatched.
6. Status comes from `claude agents --cwd <path> --json`; output from `claude logs <id>`.
7. On completion the notify hook fires. The orchestrator reads the result, updates the registry and summarizes for the owner.

Steps 2 to 4 run through `scripts/dispatch.sh <project> <level> <brief>`. In order, it reads the usage-mode file and refuses or queues the task if the mode does not allow the level, checks the concurrency and daily caps, verifies the path against the registry, adds the knowledge folder with --add-dir, starts the session with the chosen --model, writes the ledger row and starts the watchdog. The commands above are what the script runs.

**Behavior to design around**

- Background sessions need no open terminal and survive sleep.
- A finished or waiting session left unattended for about an hour has its process stopped; the conversation stays on disk and replying resumes it. Ctrl+T pins a session so it keeps running.
- A reboot stops running sessions. Those that had progressed within 48 hours show as failed, and attaching or replying restarts them. The registry must record this.
- **Base branch.** Each project has a base branch (registry `Base`; unset = the remote's default branch, today's behaviour). Dispatch fetches it and creates the task worktree itself from `origin/<base>` (the local `<base>` when there is no remote, with a warning; local commits on `<base>` that origin lacks stay in, with a warning), then starts the session in that worktree with `claude --bg --worktree <task-id>` (Claude Code's `worktree.baseRef` takes only `fresh` or `head`, not a branch). Cleanup counts a task branch as merged when it is in `origin/<base>` (local `<base>` with no remote), never against the main checkout's current branch, and its dry-run names the reason per item. Push prints the base as the pull-request target. Onboarding proposes a `dev`/`develop`-style branch when it exists on the remote and recent merge commits target it, and asks once; non-interactive onboarding keeps the default.
- **Shared working branch** (opt-in per project, `Work`; off by default). Every task of the project runs in one persistent worktree on that branch instead of a new worktree and branch: the one under `.claude/worktrees/` that already has it, else `.claude/worktrees/work-<branch>`, created from the same starting point as a task branch and `git worktree lock`ed so that neither `claude rm` nor Claude Code's sweep removes it. The prompt tells the session to commit there, not to switch or push branches, to leave nothing uncommitted, and to merge the base in first if it has moved. A fresh dispatch is refused while the worktree has uncommitted or untracked files, and queued while a session of the project is paused or waiting (the one slot it has, whatever `project-slots` says, covers working ones). Project setup runs once in that worktree; the test baseline is taken at the branch's tip. Cleanup never removes the worktree or branch, `unigent push` and `pr` refuse the branch, and the task-session guard denies pushing it and `unigent release`. `unigent release <project> [--dry-run]` fast-forwards the base from it, locally only: refused when it is not a fast-forward or a task is working. `unigent dev-mode on`, run from a checkout of that repository, points Claude Code at this worktree; `off` returns to the published version and `status` names the folder, branch and commit.
- **Pull requests.** `unigent pr <project> [branch] [--dry-run] [--title T] [--body-file F]` pushes the task branch (never forced; shared branches refused as in `unigent push`) and opens a pull request into the project's `Base`. The host comes from the remote URL: github.com and GitHub Enterprise use `gh pr create`, `dev.azure.com` and `*.visualstudio.com` use `az repos pr create`, GitLab uses `glab mr create`. With the CLI missing or the host unknown it pushes and prints the web link that opens the page. Title and description come from the task's `result.md` (summary, evidence) and `handoff.md` (live-change steps), secrets masked, unless the flags override them; no attribution line is added or removed. Both `push` and `pr` apply the owner's account preference first (see "Personal preferences"). An open PR for the branch is reported, not duplicated. After creating it the command reports the id/URL and the host's merge status; on a conflict it names the conflicting files, worked out in a throwaway worktree. Task sessions merge `origin/<base>` into their branch before writing the result so the PR starts mergeable.
- In a git repository, a background session works in its own worktree (created by dispatch, see above) before editing, then renames the branch Claude Code gave it (`worktree-<name>`) to `<type>/<slug>` (`fix`, `docs`, `chore`, otherwise `feature`; a numeric suffix if the name is taken; never a shared-branch name) and records it in `branch.txt` in the task folder. Cleanup deletes only branches recorded that way (and legacy `worktree-*` ones) that are merged and were created after onboarding; push defaults to the recorded branch.
- `--bg` cannot be combined with `-p`.
- Each session uses subscription quota independently.
- Agent view is a research preview, so commands and shortcuts may change.

**Caps are reserved.** The cap checks run under a lock (`<home>/.unigent/slots/lock`); a dispatch that passes leaves a reservation there, counted like a running session until the registry is written. A lock or reservation whose process is gone, or older than 30 minutes, is dropped.

**Cleanup of blocked sessions.** A session listed as blocked with no process is finished, unless its turn failed (it can still be replied to), its task's result asks the owner something with no reply recorded since, or the registry says it is waiting or paused. The unmerged-work checks apply as to any other. Sessions are listed once per run (again just before a worktree is removed); when the listing fails, no session or worktree is touched.

## Worktree setup and test baselines

Both are per-project and opt-in; a project with no config behaves as before.

**Config format** (`key: value`, `#` comments): `setup:` (repeatable, run in order), `test:`, `runner:` (`pytest|vitest|jest|phpunit|pest|go|plain`), `copy:` (repeatable relative file), `copy-secrets: yes` (home file only). Storage: `<home>/projects/<project>/project.conf` (default), or `.unigent/project.conf` in the repo when the home file holds `store: project` and `sha256: <hash of the confirmed repo file>`. Dispatch reads the repo file from the main checkout and skips it, saying so, when the hash differs. `unigent onboard --setup` proposes (`scripts/projcfg.py detect`) and saves only on `--apply` or a `y` on a terminal.

**Setup run.** After dispatch creates the task worktree and before `claude --bg`, `projcfg.py run-setup` copies the listed files, then runs each setup command through `bash -c` in the worktree, under one total limit (`UNIGENT_SETUP_TIMEOUT`, default 240 s, so dispatch stays inside a tool call's limit). The process tree is killed on timeout. Output is scrubbed line by line into `<task folder>/setup.log`. The result goes to the session's prompt ("already ran" or "did not finish" with the failing command and last lines) and a failure writes a `setup-failed` ledger row (kind only). It never aborts dispatch. When dispatch makes no worktree (not a git repo, or the session enters its own), the prompt lists the commands for the session to run.

**Tool lookup.** `projcfg.popen` (setup and test commands) sets `PATH = base PATH (unchanged, first) + login-shell PATH + existing user-local bin dirs`, deduplicated and append-only. The login PATH comes from `$SHELL -l -c 'printf "%s" "$PATH"'` (non-interactive, 10 s limit, never a project file), cached as `<home>/cache/login-path` (`shell`, epoch, PATH; refreshed after 24 h or when `$SHELL` changes). Opt out with `off` in `<home>/setup-path` or `UNIGENT_USER_PATH=off`. On a non-zero exit whose output says `X: command not found` (or exit 127), the log gets `missing tool: X. Fix: ...`, the setup summary line (dispatch output, session prompt) carries the same, with `corepack enable` for pnpm/yarn and an explicit `setup: PATH=... <command>` otherwise.

**Copy rules.** Paths must be relative, resolve inside the main checkout and not be symlinks. `.env*` (except `.env.example|sample|template|dist`), `*.pem *.key *.p12 *.pfx *.keystore`, `id_rsa*`, `id_ed25519*`, `.npmrc`, `.netrc`, `credentials*`, `secrets*` are refused unless the home config says `copy-secrets: yes` (then copied with a warning in the log). Claude Code's `.worktreeinclude` is the recommended route for placeholder config.

**Baseline cache.** `<home>/baselines/<project>/<commit-sha>.json`: `{commit, command, runner, exit, ids, tail, recorded}`; newest 20 kept; `baselines/` is in the home's `.gitignore` (existing homes gain the line at the next session start). `unigent baseline record` runs the test command on the clean base commit (refused when the tree has tracked changes, when setup failed, or when the command exits 2 or more with no failing ids; `--force` overrides), is a no-op when that commit already has a baseline, and writes atomically (first writer wins). `unigent baseline diff` reruns the suite and prints new failures, fixed ones and the count of known ones. With the plain runner it compares exit codes and prints the tails; without a baseline for the commit it says so and calls nothing "new". Dispatch gives the session the exact commands, with the base commit it cut the worktree from.

**Verification depth.** The brief's `Checks:` line is `full` (default; missing, empty or the template's placeholder mean full, and the prompt is then exactly what it was before this setting) or `light`; any other real value refuses the dispatch. Light adds one rule to the prompt: run the build or a syntax check and one targeted check of the changed behaviour, no full screenshot sets, Lighthouse or multi-format regeneration unless the change touches them, and name the checks run in the result. The "Done when" criteria still apply. Ledger tag `checks=light`. `unigent reply ... --checks light` (and the live follow-up message of dispatch) carries the same sentence; the orchestrator rules keep `Live change: yes` and high-risk work on full.

**Status never hangs.** The merge check (with its after-merge hook) and `cleanup.sh --auto` run as detached jobs (`housekeeping.sh`, one of each at a time). `status` does not wait for them: it prints each finished run's output once, with the time it finished (`UNIGENT_STATUS_WAIT` makes it wait that many seconds). A pid file counts only while that process is running `housekeeping.sh`, and the job removes it on exit. Cleanup fetches all projects side by side, 10 s each (`UNIGENT_FETCH_TIMEOUT`), before it checks what is merged. Build lookups run side by side, 4 s (`UNIGENT_BUILD_TIMEOUT`). Every skip is printed. `dispatch` marks a task `launching` until its session is listed, so a cleanup running meanwhile leaves the new worktree alone.

**Status starts Python once.** Starting an interpreter costs far more than anything status reads, and it started one or more for every project and session: 6 s on a home with 16 projects, 38 open sessions and 200 tasks. `status.py` now does all the Python work of a call in one process: it refreshes the registry from the listing and the task folders, then prints the usage, the table and the live changes, asking git once per project. Bash keeps what only it can do on every platform: the `claude` calls, the pid checks, starting auto-resume workers and the housekeeping jobs. Only with `UNIGENT_STATUS_WAIT` set is the output printed by a second process, after the wait, so it shows what the jobs changed. `tests/e2e/96-status-speed.sh` builds a home of that size and counts the Python starts, not the seconds, so a busy machine cannot fail it.

**After merge.** `livechg.py scan` (run by `unigent status` and `unigent cleanup`, before any branch is deleted) looks at every task folder whose result says `Status: done` and whose branch (branch.txt) is an ancestor of the project's base ref (origin/<base>, else local <base>). It writes `merged.txt` (`<merge commit> <date> <ref>`) into the task folder, a ledger row `merged`, and runs `<home>/hooks/after-merge <task> <project> <branch> <pr id|-> <result.md>` once from the project folder (60 s limit; env `UNIGENT_TASK`, `UNIGENT_PROJECT`, `UNIGENT_BRANCH`, `UNIGENT_PR`, `UNIGENT_RESULT`). The marker is written first, so a failing hook is not retried on every status. If the brief says `Live change: yes`, status lists the task as "merged, not confirmed" until `unigent confirm` writes `confirmed.txt` and a ledger row. The build run comes from the host chosen by the remote URL (`gh run list --commit`, `az pipelines runs list` filtered by source version, `glab api projects/:fullpath/pipelines?sha=`), with a 4 s limit per call; no CLI, no sign-in or an unknown host reads "unknown". The plugin never probes the app itself: how to check it is the handoff's "How to check the live app" line. Squash and rebase merges are not detected. A branch with no commit of its own (its tip is the `start.txt` commit dispatch wrote, or its reflog holds only its creation, renames and fast-forwards from the base) is not merged, and a record made for one is taken back. A rebased merge counts when `git cherry` shows no `+` line, the branch has no merge commit and merging it would leave the base unchanged (`git merge-tree`, git 2.38+); a squash of several commits is not recognised.

**Lessons review.** `lessons.py` parses unreviewed (`- [ ]`) inbox lines, treats lessons with the same normalized text or a similarity of 0.9 or more as one, and writes proposals under `knowledge/proposals/<date>/`. Where a lesson goes: any lesson touching a project with a Group goes to `group-<group>.md` only; otherwise a lesson seen in two or more projects, or starting with `general:`, goes to `pattern-<slug>.md`; the rest to `project-<name>.md`. Handled lines become `- [x] ... → proposed <date>`. Nothing is written to a project's CLAUDE.md, `knowledge/patterns/` or `groups/`.

**Report.** `report.py` reads ledger.md and the inbox's open-item count, nothing else. Thresholds for suggestions are constants at the top of the script.

**Short results.** result.md fields are short by rule (Summary at most 2 sentences, Evidence at most 3 lines, Open questions only real decisions); the orchestrator's own report is 5 lines. Reasoning lives in handoff.md.

A setup command that is not installed is named on a line of its own (`ATTENTION: …`) the first time, and again only after setup has worked in between or another command is missing.

## Escalation ladder and project sessions

Every task starts at the cheapest level that can do it and moves up only on evidence. Anthropic reports that multi-agent systems use roughly 3x to 15x the tokens of a single agent, and that a well-prompted single agent often matches them, so a team is the exception, not the default.

| Level | What runs | Allowed when | Approval |
| --- | --- | --- | --- |
| L0 | The orchestrator answers directly, or starts one short low-effort run that is not an escalation | Questions, lookups, one-file edits of about 10 tool calls or fewer | None |
| L1 (default) | One project session with one agent: plan, build, then self-check against written criteria. No subagents | One project, clear scope, one coherent context | Automatic; the orchestrator logs the level |
| L2 | L1 plus at most one read-only helper, named in the brief: `plan` (the verifier criticises the plan), `diff` (the verifier checks the result) or `research` (a researcher on a cheaper model) | A wrong plan would be costly to redo, the result needs independent verification, or reading would flood the main context | Orchestrator, with a one-line reason in the ledger |
| L3 | The project session as lead, plus up to 3 subagents chosen from researcher, verifier, builder and designer, with parallel worktrees for independent parts | Large, parallelizable or high-risk work, after L1 or L2 showed a real constraint | The owner, shown the expected 3x to 15x cost multiplier |

Escalation evidence: the context overflows, verification fails twice, or the work splits into independent parts. After each task, the next one starts again at L0 or L1.

&#91;embedded content: escalation ladder · L0 to L3\]

The default is one agent; helpers and teams are added one step at a time, each needing evidence and, at L3, the owner's approval.

**Roles**

Anthropic advises splitting work by context boundary, not by job title, and names planner, implementer and tester splits as a poor fit. The role set is therefore small, with critic and tester duties placed in the verifier.

| Role | Job | Levels | Suggested model tier |
| --- | --- | --- | --- |
| Lead | The project session itself: does the work at L1, coordinates at L3 | L1 to L3 | Sonnet for well-scoped work, a stronger model for complex tasks |
| Researcher | Reads large material and returns a short, sourced brief so the lead's context stays small | L2, L3 | Lighter |
| Verifier | Checks the result against written criteria that include a negative test, without the builder's reasoning | L2, L3 | Middle |
| Builder | A separate writer, used only for independent parts in their own worktrees | L3 | Middle |
| Designer | UI or structure proposals, added only to UI projects, with a design MCP server inline | L3 | Middle |

**Rules**

- One writer per folder. Parallel builders run only in separate worktrees (`isolation: worktree`) and the lead merges. All other parallel work is read-only.
- A short plan.md comes before any build at L1 and above. The lead saves it before editing, so a restart resumes instead of redoing.
- The verifier gets the brief, the criteria and the diff. At most two verify-fix rounds, then the lead stops and asks the owner. For a bug fix, the criteria must include reproducing the failing case first and rerunning it after the fix.
- Briefs state the objective, output format, tools, boundaries and criteria. Vague briefs cause duplicated work.
- Handoffs go through the task workspace, the files in `<project>/.agent/tasks/<id>/` (brief, plan, research, verify, result and handoff), passed as references, not copies. The folder is committed on the task's branch together with the work, and holds no credentials or client data.
- Subagents started from a main conversation run in the background by default and report in a later turn, so the lead waits for results before any dependent step. If a background session does not pick up results reliably (test T9), set `CLAUDE_CODE_FORK_SUBAGENT` to 0 for those sessions.
- Master role definitions live in unigent and a script installs them into \~/.claude/agents/. Every role file sets its own model, because subagents otherwise inherit the session's model. Role files omit the Agent tool; only the lead session spawns subagents, and only at L2 and L3. Files are versioned in git and installed only when no session is working, never edited mid-task.
- One session per task. Resume only within about an hour of the last activity or when the context is small; otherwise start fresh from the task workspace, because an idle session reprocesses its whole context.

## Questions from task sessions

A task session never opens a dialog; it ends its turn with `Status: needs input` and a `Question:` block. The orchestrator shows it to the owner and relays the answer with `unigent reply <project> "<words>" [--context "<facts>" | --context-file F]`.

- The owner's words are passed verbatim and are never invented or chosen for them. Rationale: a session must be able to trust that "Reply from the owner" is the owner's decision.
- Facts the orchestrator has verified (an offered option is already done, findings it re-checked since) travel in a separate, labelled part: "Context checked by the orchestrator (facts, not the owner's decision)", stating what was checked and how. Rationale: without it a session keeps acting on stale findings and asks about finished items for several turns. Context never selects an option for the owner. When the owner just says "yes" to a suggestion the orchestrator wrote, the suggestion's text goes in the context so "yes" has a referent.
- Both delivery paths (live SendMessage text, and resume) build the same two parts. Without `--context` the message is exactly the owner-only form.
- The task folder's `replies.md` records both parts apart (secret-looking values masked), and the ledger row notes "with orchestrator context" on the resume path.
- Task-session side: before asking the owner to request or do something, re-check stale findings when a cheap read-only check exists; treat orchestrator context as facts to verify or use, not as decisions.

## Persistence, history and knowledge

Files are the source of truth. The orchestrator's conversation can be compacted or restarted, so nothing important lives only there.

| Layer | Location | Written by | Retention |
| --- | --- | --- | --- |
| Registry | registry.md | Orchestrator and status.sh | Kept in git |
| Turn log | projects/\<name>/log.md | Stop and SubagentStop hooks, using last\_assistant\_message | Gitignored, because model output can contain client data |
| Raw transcripts | history/ (gitignored) | SessionEnd hook copying transcript\_path | Short-lived archive |
| Harness sessions | \~/.claude/projects/ | Claude Code | 30 days by default |

**History rules**

- The transcript file is written asynchronously, so archive it at SessionEnd, not mid-session.
- A copy in history/ is a record, not a resumable session. Resuming reads from \~/.claude/projects/.
- Set cleanupPeriodDays to a large value such as 3650 in user-level settings only. Avoid 0, because reports conflict on whether it keeps transcripts or stops writing them. A project-level value has been reported to apply machine-wide.
- Transcripts are plaintext and can contain credentials. Keep history/ out of git and shared drives, and have a monthly job delete history/ copies older than 90 days. Because retained transcripts may hold secrets, prefer a shorter cleanupPeriodDays such as 90 unless long retention is needed.

**Knowledge loop**

1. A project agent appends a candidate lesson to knowledge/inbox.md with the date, project and evidence.
2. The owner reviews the inbox weekly and promotes an item to knowledge/patterns/ or .claude/skills/, or discards it.
3. Promoted patterns are indexed in the orchestrator's CLAUDE.md and referenced from project CLAUDE.md files that need them.
4. Stale entries are pruned in the same review, because contradictory instructions make Claude pick one arbitrarily.

Project-specific skills stay inside their project. Descriptions of global skills load in every session, so the global set stays small.

Project sessions start outside unigent, so the brief names the relevant pattern files by absolute path, and the dispatcher adds the knowledge folder with `--add-dir`. Whether `--add-dir` works with `--bg` is to be validated.

## MCP, permissions and security

The orchestrator carries almost no MCP servers. Each server is attached only where it is needed.

**MCP rules**

| Scenario | How |
| --- | --- |
| Server needed by one project | Define it in that project's .mcp.json (background sessions) or inline in a subagent's mcpServers |
| Server is off in the orchestrator but a subagent needs it | Inline mcpServers definition on that subagent. A by-name reference shares the parent's connection and probably fails when the parent has it off (unverified) |
| Withhold a server from a subagent | disallowedTools: mcp\_\_\<server>, or mcp\_\_\* for all |
| Give a subagent every tool of one server | tools: mcp\_\_\<server>\_\_\* |

Managed policy still applies: --strict-mcp-config, enterprise MCP configuration and allowedMcpServers/deniedMcpServers can block a server, which is then skipped with a warning. Inline servers in a project's .claude/agents/ load only after the folder is trusted. The mcpServers field is ignored for plugin subagents.

**Permissions**

- Orchestrator: allow only the dispatcher scripts and read-only claude subcommands (agents, logs). It does not edit project code.
- Project sessions: a tools allowlist per project, and deny rules for reading .env files and secrets paths.
- Background sessions surface permission prompts to the owner, so safe repetitive commands are pre-allowed. Otherwise sessions wait in needs-input.

**Security**

- No credentials, API keys, tokens, private keys, personal data or client data in the registry, logs, knowledge base, templates or briefs. Use placeholders such as YOUR\_API\_KEY and environment variables.
- If a secret appears in a transcript, rotate it.
- Prefer synthetic or anonymized data in tests, screenshots and reports.
- history/ and projects/\*/log.md stay gitignored. The registry, ledger, knowledge and groups folders are reviewed before any commit, and the git remote for unigent is private and never shared, because it holds client names and paths.

## Signed approval

Home setting `approval` (`signed` | `off`; default `off`, today's behaviour). Signed: dispatch adds a rule to the task prompt. A high-risk step (production, data migrations, authentication, billing) needs `unigent approve --verify <task folder>` to succeed; a relayed `Reply from the owner` or a brief line `Plan approved by the owner` is not enough. On failure the session ends `Status: needs input` and names the owner's command, `unigent approve <project|task> ["note"]`.

Mechanism: `scripts/approve.py`. The key is 32 random bytes in `<home>/.unigent/approval.key` (mode 600, created on first approval, in the home's `.gitignore` through `.unigent/`, never printed or logged). A record is one JSON line in the task folder's `approvals.jsonl`: task, project, time, nonce, masked note and `HMAC-SHA256(key, task|time|nonce|sha256(note))`. `--verify` recomputes it, so a record for another task, an edited note or a hand-written line fails. The ledger gets an `approved` row (no content). The guard hook (`guard.py`) is installed in task sessions and, with `--approve-only`, on the orchestrator's Bash and PowerShell calls: it denies `unigent approve` (except `--verify` and `--list`), `approve.py` and any command naming `approval.key`.

**Threat note.** Protects against prompt injection through relayed messages: text in a task's output, a web page, a file or a chat that the orchestrator relays, or that talks the orchestrator into writing "the owner said yes", cannot produce the signed record, because only the owner's own command can, and sessions verify the record instead of trusting words. It also covers the orchestrator model being talked into running the command (the guard denies it). It does not protect against: anything running as the same OS user that reads the key file or runs the command outside the guarded tools (another process, a shell the model got by other means, a hook-less client); an owner who approves without reading the note; a session that skips its rule (the rule is prose, like the others; only the guard is mechanical); approval of one step being reused for another in the same task (the note says what was approved, the session must match it); non-high-risk pushes, which stay under the existing guard. Treat it as a speed bump against injected text, not as access control.

## Usage control

Subscription usage is a rolling five-hour window plus a weekly window, shared with claude.ai chat, and every subagent request counts against it. Anthropic reports that agents use about 4x the tokens of chat and multi-agent setups about 15x, measured against chat; against a single agent the figure is 3x to 10x or more. The design therefore spends tokens only where the task justifies it, and enforces what it can mechanically. Instruction-only controls are marked as such, because the model can ignore them.

**1. Admission: what gets to run**

| Control | How | Enforcement |
| --- | --- | --- |
| Escalation ladder | Level chosen per task, default L1, written to the ledger | Instruction |
| Usage mode | A one-word file, `usage-mode`, that the owner sets from `/usage`: green, amber, red or freeze. dispatch.sh refuses levels the mode does not allow | Mechanical, pending T15 |
| Queue | Refused work is appended to queue.md and dispatched when the mode allows | Mechanical, pending T15 |
| Brief quality | Objective, output format, tools, boundaries and success criteria, from the template | Instruction |

**2. Caps: how much can run at once**

| Control | Initial value | Enforcement |
| --- | --- | --- |
| Concurrent project sessions | Home setting `max-working` (default 2, maximum 4; any other value means the default): working task sessions across projects; waiting ones are not counted. 1 at L3 unless `l3-slots` says 2. Queue reason `concurrency cap: working N/M`. Checked by dispatch.sh using `claude agents --json` | Mechanical, pending T12 |
| Sessions per project | Home setting `project-slots` (default 1, maximum 3; any other value means the default): task sessions of one project that are working or waiting on a prompt, each extra one in its own task worktree and branch. Stays at 1 for a project with a shared working branch (`Work`: one worktree) or without a git commit; dispatch says so. Queue reason `project busy: … (project slots N/M)`. The registry row holds the latest dispatched session; the others are recorded in `projects/<name>/sessions` (session, task ID, level, status, paused), so `unigent reg get` answers as before and `unigent reg sessions <project>` lists all. Status, hooks, watchdog, auto-resume, pause, reply, resume, close, cleanup, reuse and the live panel act on a session by its ID or task ID; when more than one fits and none is named, the command refuses and lists them | Mechanical |
| Subagents per session | 3 maximum, depth 1 (`CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS=3`) | Mechanical, pending T10 (depth 1 comes from omitting the Agent tool in role files) |
| Wall-clock budget | L1 30 min, L2 45 min, L3 90 min; a watchdog calls `claude stop`. Past the budget it waits while a subagent works (a transcript under `<session>/subagents/` written in the last 15 minutes, `UNIGENT_WATCHDOG_SUBAGENT_MIN`), with no upper limit; ledger `watchdog-wait`. Before any stop it keeps the `result.md` this turn wrote, else writes an interim one (`Status: blocked`, marked `Interim:`; task files, branch and change counts, nothing from the conversation), which `status` and auto-resume look past; an earlier result moves to `result-previous.md`. The `watchdog-stop` row says why and what was written | Mechanical, pending T13 The watchdog is given its task ID, and takes a session as gone only after 3 successful listings without it; a failed listing counts for nothing. |
| Review rounds | 2 verify-fix rounds, then ask the owner | Instruction |
| Attachments | `dispatch --attach <file>` (repeatable) copies files into the task's `context/` and lists them in the brief; refuses missing files and files over `UNIGENT_ATTACH_MAX_MB` (25) | Mechanical |
| Close by hand | `unigent close <project> [session] [--finished]` (and the live panel, which asks y/n for each session): `claude stop` on unigent's own task sessions only; when that fails for a listed session with no process left (no live pid, its session id in no process's arguments), it counts as already stopped. When that cannot be told, the failure stands. Refused while working, at an open prompt, paused, waiting for input, or while the registry calls the current session working. `--finished`: idle with a result of done or failed. The conversation, worktree and branch stay; cleanup's rules are unchanged. Ledger event `closed` | Mechanical |
| Session reuse | Setting `session-reuse` (on by default) and optional `reuse-idle-minutes` (unset: reuse at once; a number makes a finished session wait that long): a finished (result done or failed), open, idle session is stopped and replaced; stopping it also stops processes it started, so dispatch lists the long-running descendants it can see (names and ids only) by the new task; `Fixes:` of its task resumes it in place; working, waiting and paused sessions are never touched. Idle time is the transcript's age. Ledger event `reused` | Mechanical |
| L3 slots | Home setting `l3-slots` (default 1, maximum 2): how many L3 tasks may work at once. With 2 the second is on another project, or on the same one when `project-slots` allows it; the total working cap (`max-working`) still applies | Mechanical |
| Auto-resume | A task session whose last turn ends on a transient API/network error (the list in `scripts/autoresume.py`: cut-off responses such as "went to sleep mid-response" on `API Error` messages, ENOTFOUND, ECONNRESET, ETIMEDOUT, "response stopped arriving", 5xx or overloaded; never a `Status:` result and never a long answer) is continued by `scripts/autoresume.sh`, started detached by the StopFailure hook (an API error runs it instead of Stop), the Stop hook (`hook.py log-turn`) or `status.sh` from the transcript's last turn. A session listed as blocked is retried only if its transcript ends on an API error. The next attempt's wall-clock time is stored (`.unigent/autoresume/<project>.<session>.due`): a slot missed during sleep runs on wake, one whose worker died runs at the next `status`; the budget is judged at the slot's time, and the first retry after a sleep ignores it. A non-transient error, or any with auto-resume off, sets Status `failed` with ledger `turn-failed`. Backoff `auto-resume-delays` (default `1 3 10` minutes, max 5 entries) is also the attempt limit. Before each attempt it re-checks: same session and task, registry status working, idle or failed (not paused, needs-input or stopped), session not working, no `Status:` result, time budget (since the task's latest start row) not spent, usage mode not red or freeze. The resume uses the reply path (`claude --resume <id> --bg`, same settings) with a note labelled as automatic from the orchestrator. Ledger: `auto-resume` (attempt n/max), `auto-resume-failed`, `auto-resume-skipped`, `auto-resume-gave-up`; gave-up sets Status `failed` and sends one notification. While a worker waits, the Stop hook's needs-input notice is suppressed and `status` keeps the project `working`. `auto-resume: off` stops all retries | Mechanical |
| Daily dispatch cap | 6 tasks at L1 or above by default (owner-set in `daily-cap`), counted from the ledger | Mechanical, pending T15 |
| Idle burn off | `CLAUDE_CODE_GOAL_CHECKIN_MINUTES=0`, `crossSessionInbound` set to hold, `autoContinueAtUsageLimit` off, prompt suggestions off, no loops or scheduled tasks inside project sessions | Settings, pending T14 |

Parallel sessions save wall-clock time, not tokens, which is why the starting caps are low.

**3. Per-request cost: making each token count**

- Route models by level through `--model` and each role's own `model:` line. Use the lighter tier for researchers and simple work, and a stronger model only where the task needs it.
- Use lower effort for simple work, since thinking cannot be turned off.
- Start a fresh session per task. Every request resends the whole context, and an idle session past the cache lifetime pays to reload it.
- Run related work in one burst while the cache is warm.
- Keep each CLAUDE.md under about 200 lines and move rarely used rules into skills, which load on demand.
- MCP hygiene: orchestrator near zero, project sessions only the servers the project uses, and extra servers inline on the one role that needs them. Prefer CLI tools over MCP servers where they exist.
- A PreToolUse hook trims noisy command output, for example test runs, to the last 100 lines.
- Plan before build, so a wrong direction is caught while it is cheap.
- Pass handoffs as file references, not pasted content.
- The orchestrator never polls sessions or reads transcripts in its own context; scripts do that. It `/clear`s between unrelated requests, which is free.

**4. Measurement: learning what things cost**

- A Stop and SubagentStop hook appends one ledger row per task: project, level, model, start, end and outcome. It records counts and times only, never token figures or content.
- A weekly audit with `/usage` (which attributes usage to skills, subagents, plugins and MCP servers) and `/insights`.
- A calibration fortnight: for L2 and L3 tasks, note the plan percentage before and after, so the usage-mode thresholds come from real data.

**Usage modes**

| Mode | Allowed | Initial trigger (to be tuned) |
| --- | --- | --- |
| Green | Up to L3, with approval | Below about 50% of the five-hour window and 70% of the weekly one |
| Amber | L0 and L1 only, no new parallel sessions | Above about 50% five-hour or 70% weekly |
| Red | Finish running work and queue everything new in queue.md | Above about 80% five-hour or 90% weekly |
| Freeze | Nothing is dispatched | Set by the owner at any time |

**Limits of this design:** no programmatic quota readout has been confirmed, so the owner sets the mode by hand from `/usage`. Dollar figures and `--max-budget-usd` are not meaningful on a subscription, so budgets are in minutes, subagents and daily tasks instead. The thresholds above are starting guesses.

## Token use

Most of the cost is the model re-reading its own context, so the aim is a smaller context and fewer calls, with the same work done. Measured over 15 days of real use (28 Dec 2026, list prices): the orchestrator cost more than all task sessions together, and 62% of its cost was re-reading context.

| Measure | Where | Why |
| --- | --- | --- |
| Compact at 150,000 tokens in the orchestrator | `autoCompactWindow` in the home's `.claude/settings.json`; the session-start sync adds it only when the key is missing, so the owner's own value stays | Simulated: orchestrator cost roughly halved |
| Compact at 250,000 and keep 12,000 characters of a command's output in task sessions | `session_args` (`--settings`); the rest of a long output goes to a file the session can read. Both confirmed to apply to `claude --bg` (2.1.358) | Sonnet's default window is 1M |
| Bundled skills left out of task sessions | `skillOverrides` turns each one off unless a brief names it; plugin, user and project skills stay. Not `disableBundledSkills`, and `workflow-authoring` stays on: without that skill its text moves into a tool's description (measured: 6.6k more, against 2.9k saved) | Start of a task session at L1: 60.2k to 57.1k tokens |
| One call for a report | `unigent result <project> [task]` | Was `unigent home` plus `cat` |
| Delegated investigation, quiet idle notices, `/compact` before long breaks, `# Compact instructions` | `templates/orchestrator.md`; rare procedures in `templates/orchestrator-procedures.md`, copied to `<home>/.unigent/procedures.md` and read when needed | The rules file is itself re-read on every call |
| The questions hook speaks only when something is new | `questions.py --hook` | Reminder-only injections stay in the context for good |
| Measurement | `unigent report --tokens [--since DATE]`: cost per orchestrator and task level, subagents apart, from transcript usage counters and a price table that records its source and date. Counters only, never message text; a model not in the table is listed as unpriced | So the effect can be checked |

Rejected: 5-minute caching for task sessions (it would have cost about 12% more). The L3 model is the owner's decision.

## Switching tools

Sometimes the Claude subscription is about to end or the usage mode is red, and the work has to continue in Google Antigravity. The design makes every project resumable from its files alone, so either tool can pick up any task.

**Tool-neutral files**

| Need | Claude Code | Antigravity | Approach |
| --- | --- | --- | --- |
| Project rules | CLAUDE.md | AGENTS.md or GEMINI.md, read from the workspace and parent folders up to the repository root | Keep the real rules in AGENTS.md; CLAUDE.md is a one-line import of it (import behavior unverified, see T18); the sync script inlines group rules into AGENTS.md |
| Skills | `.claude/skills/` | `.agents/skills/` (older `.agent/skills/` still read) | Same SKILL.md format; the sync script writes group skills to both |
| Task state | `.agent/tasks/<id>/` | Same files, read as plain Markdown | No change needed |
| MCP servers | Project MCP config | `mcp_config.json` under the Antigravity config folder | Configured separately, per project, never globally |

**Adapter interface**

Each tool has `scripts/adapters/<tool>.sh` with the same verbs: available, capabilities, list, start, resume, stop, send, result, remove. Callers use `adapter <tool> <verb>` and `agents_raw` (lib.sh). `agents_raw` merges every tool's sessions into the shape of `claude agents --json`, so status, caps, watchdog, pause, close and cleanup read them alike. When `claude agents` fails, the merged listing fails too: a partial list would read as "those sessions are gone". A session's tool is known from its agy state file (`<home>/.unigent/agy/<id>.json`); the registry `Tool` column names the latest session's.

**The agy adapter** (`scripts/agy.py`)

- A detached runner starts `agy -p --output-format stream-json` in the task worktree and waits for the conversation ID and for the guard's marker. Without both it kills the run and dispatch refuses.
- "Finished" is the process exit; the final message then goes through the same `log-turn` path as Claude's Stop hook. No event stream is stored.
- A question is a result with `Status: needs input`; `reply` resumes with `--conversation`.
- Guard, three layers: an environment that gives git no transport and `gh` no account; a PreToolUse allowlist hook (`scripts/hooks/agy_guard.py`) installed per launch as a git-ignored workspace plugin; agy's own `--settings` deny rules. agy hooks fail open on their own errors, which is why the runner tests the deny before launch. Residual: deliberate evasion by a script is not stopped, so deploy and live-change tasks are refused on agy.

**Switching** happens at a task boundary with `--continue-task <task-id>`: a new session, on either tool, in the same worktree and task folder. Every session above L0 keeps `progress.md` current for it. The earlier `result.md` is renamed `result-previous.md`, so it is never read as the new session's.

Moving a task to another tool is an owner decision per task, because it sends project content to another vendor. The verification criteria stay identical.

**Phases**: agy (built); Codex CLI; Cursor CLI; Grok Build (each needs its resume, hook and terms checked first: nothing is verified, none is installed); then per-tool usage and live progress.

**What does not carry over**: role subagents, live messaging, needs-input hooks, auto-resume and usage tracking are Claude-only; MCP servers and credentials are set up per tool; a model's memory never moves, only the files.

## Templates

Project sessions start with no memory of the orchestrator's conversation, so every brief is self-contained. The result comes back as the session's final message, which the Stop hook copies into the project's log.md.

**Task brief** (templates/task-brief.md)

```markdown
# Task brief
Project: <name>
Path: <absolute path>
Goal: <one sentence>
Done when: <checkable criteria>
Context: <files, issues, constraints>
Read first: the project's CLAUDE.md and <pattern files, absolute paths>
Out of bounds: <what not to touch>
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
```

**Task result** (templates/task-result.md)

```markdown
# Task result
Status: done | blocked | needs input
Summary: <three lines at most>
Evidence: <test output, diff summary or command run>
Files changed: <list>
Open questions: <list>
Next step: <one line>
Lesson candidate: <optional, one line for knowledge/inbox.md>
```

**Handoff** (templates/handoff.md)

```markdown
# Handoff
Goal: <one sentence>
Done: <list>
Next: <list>
Files touched: <list>
How to verify: <command or steps, including the negative test>
Decisions: <list, with reasons>
Open questions: <list>
```

Placeholders only: a handoff never holds credentials, tokens or client data.

## Visibility in VS Code

The VS Code sessions list shows past and running conversations for the folder that is open, so the design depends on background sessions appearing there. That one point is unverified.

| Question | Answer | Status |
| --- | --- | --- |
| Does the list show running conversations for the open folder? | Yes | Documented |
| Which status filters exist? | Needs input, Working, Completed; a blue dot on a tab means Claude waits for permission | Documented |
| Do subagents appear as their own conversations? | No; they show in the agent map via /tasks inside the parent session | Documented |
| Do sessions started with claude --bg appear in the project's list? | Expected, since each is a full session rooted in the project | Unverified |
| Do they still appear when they run in a worktree under .claude/worktrees? | Unknown | Unverified |
| Can a running background session be opened in VS Code without conflict? | Unknown; Claude resumes an interrupted step unless another process holds the session | Unverified |
| How long do sessions stay listed? | Archived after 14 days idle by default; deleted after 30 days by default | Documented |
| Can the owner watch the lead delegate? | The lead's conversation shows each delegation, and /tasks lists running subagents. With Claude Code v2.1.286 or later, background subagents keep running when a turn is stopped | Documented for interactive sessions; unverified for a background session opened from VS Code |

Fallback if the sessions do not appear: run `claude agents --cwd <project>` in a VS Code terminal pane for the live view, and rely on the registry for the orchestrator's own view.

## Risks and open questions

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Background sessions do not appear in VS Code | R7 fails | Run test T1 first; fall back to claude agents in a terminal pane |
| The orchestrator's context grows and compacts | Routing memory is lost | Files are the source of truth; results return as short summaries |
| Work lands in the wrong project or on a stale CLAUDE.md | Wrong context | The dispatcher checks that the path and CLAUDE.md exist; new projects need owner confirmation |
| Parallel sessions write shared \~/.claude state | Corrupted memory or skills | Low concurrency; only the owner promotes skills; worktrees for same-repo work |
| Knowledge rot | Contradictory guidance | Weekly review, dates on every entry, pruning |
| A reboot stops running sessions | Lost progress | Registry marks them failed; resume with --resume |
| Quota burn | Throttling | Concurrency cap (2 by default), wall-clock and daily caps, and the usage mode |
| Research-preview features change | Scripts break | Keep all claude commands inside one dispatcher script |
| Secrets in transcripts | Exposure | gitignored history, environment variables, rotate on exposure |
| Role overhead: multi-agent work used by default | Token and quota burn, slow delivery | L1 is the default; escalate only on evidence; the usage mode gates dispatch |
| Parallel writers collide | Conflicting edits | One writer per folder; worktree isolation; the lead merges |
| Builder and verifier ping-pong | Endless loops and spend | Two-round cap, then ask the owner |
| A background lead does not wake when a subagent finishes | The task stalls | Test T9; fallback: set CLAUDE\_CODE\_FORK\_SUBAGENT to 0 so the lead waits for results |
| Lossy handoffs between roles | Rework | Task workspace files, not summaries alone |
| Client content leaks between groups | Confidentiality breach | One group per project, owner-approved sanitized promotion, per-group MCP and credentials; test T17 |
| Switching to Antigravity sends client content to another vendor | Contract or data-protection breach | Owner decision per task, check the client's contract; test T18 |
| Ledger, watchdog or usage-mode gate fails silently | Unnoticed overspend | Tests T12, T13 and T15, and the weekly /usage audit |
| Synced group copies drift from the originals | Stale rules in a project | Edit only in unigent and re-sync when no session is running; test T16 |

**Open questions**

- Does `--add-dir` work with `--bg` for sharing the knowledge folder? (T5)
- Does `--max-budget-usd` apply to `--bg` sessions? (T8; not meaningful on a subscription)
- Do Stop and SessionEnd hooks fire for background sessions as they do for interactive ones? (T4)
- Does a by-name MCP reference work when the parent session has that server off? (T6)

## Validation tests and rollout

Run test T1 before building anything else; its result decides whether R7 is met as designed.

**Validation tests**

- [ ] T1 Visibility: from a real project folder run `claude --bg --name test "list the files and wait"`, open that folder in VS Code, and check that the session appears with its Working state.
- [ ] T2 Safe open: open that session from VS Code, send a message, and check that nothing conflicts with the background process.
- [ ] T3 CLAUDE.md: ask the session to state its project rules and confirm the project's CLAUDE.md loaded.
- [ ] T4 Hooks: confirm the Stop and SessionEnd hooks fire for a background session and write log.md and history/.
- [ ] T5 Knowledge access: confirm `--add-dir` with `--bg` lets the session read knowledge/patterns.
- [ ] T6 MCP: with a server off in the orchestrator, confirm a subagent with an inline definition lists that server's tools, and check whether a by-name reference also works.
- [ ] T7 Restart: stop the supervisor or reboot, confirm the status shows failed, and confirm `--resume` restarts the session.
- [ ] T8 Budget: confirm `--max-budget-usd` takes effect with `--bg`.

* [ ] T9 Lead wake-up: start `claude --model <model> --bg` with a task that dispatches a researcher subagent and needs its result, and confirm the lead continues on its own when the researcher finishes.
* [ ] T10 Role limits: confirm the lead can spawn only the listed roles, never more than 3 at once, and that a role cannot spawn further agents.
* [ ] T11 Parallel and worktrees: run a builder with `isolation: worktree` inside a background L3 session, run a read-only verifier in parallel, and confirm there are no file collisions and the lead can merge.

- [ ] T12 Concurrency gate: confirm `claude agents --json` exposes each session's status, so dispatch.sh can count running sessions and refuse a third.
- [ ] T13 Watchdog: confirm `claude stop` ends a background session that has run past its wall-clock budget, with its work saved in the task workspace.
- [ ] T14 Flags and idle settings: confirm `--model` and the idle-burn settings (goal check-ins, `crossSessionInbound`, `autoContinueAtUsageLimit`) take effect in `--bg` sessions.
- [ ] T15 Usage mode: set amber and confirm dispatch.sh refuses L2 and above and writes the task to queue.md.

* [ ] T16 Group delivery: confirm a group plugin (or the sync script) makes a group skill and the group CLAUDE.md import available in a project in another folder, and that a project in a different group does not see them.
* [ ] T17 Isolation: confirm the knowledge-promotion step refuses to move group-specific notes into global without owner approval, and that no group's credentials or MCP servers are active in another group's session.

- [ ] T18 Tool switch: finish a small task halfway in Claude Code, write handoff.md, open the project in Antigravity, and confirm it picks up the rules from AGENTS.md, the skills from `.agents/skills`, and the task state, then completes the task with the same verification criteria.

**Rollout**

1. Build the unigent skeleton: orchestrator CLAUDE.md, registry, templates, dispatch.sh, usage-mode, ledger.md and queue.md, the watchdog, the role installer and the group sync script. Run T1. If it fails, choose the terminal-pane fallback before continuing.
2. Onboard two real projects at levels L0 and L1 only, and run T2 to T8 and T12 to T15.
3. Run one week of real tasks with the concurrency cap at 2, and review the inbox at the end.
4. Gate: promote the first patterns, and loosen caps only if there were no runaway spawns or quota throttling.
5. Enable L2 and L3 on one sandbox project only, run T9 to T11, and enable them for real projects only if those pass.
6. Add the first group with its sync script, and run T16 and T17 before adding a second client.
7. Run the tool-switch test T18 before the first subscription change.
8. Onboard the remaining projects once the stages above pass.

## Sources

Read in full (December 2026):

- [Subagents](https://code.claude.com/docs/en/sub-agents): resuming, background execution, nesting, per-agent memory, MCP servers in subagents.
- [How Claude remembers your project](https://code.claude.com/docs/en/memory): CLAUDE.md loading from parent and sub directories, --add-dir, auto memory.
- [Hooks](https://code.claude.com/docs/en/hooks): events, transcript\_path, the transcript archiving example.
- [Agent view](https://code.claude.com/docs/en/agent-view): background sessions, claude --bg, supervisor behavior, listing per project.
- [Use the VS Code extension](https://code.claude.com/docs/en/vs-code-guide): sessions list, status filters, background tasks, archiving.
- Anthropic Claude Code costs documentation (read in full)
- Anthropic engineering: how we built our multi-agent research system (read in full)
- Anthropic engineering post on when and how to use multi-agent systems (read in full)

Read only as search excerpts, so verify before relying on them: the agent teams page (experimental status), session retention and cleanupPeriodDays reports, the --max-budget-usd fix noted in release reports, the Antigravity rules and skills documentation, and the pstack write-ups.
