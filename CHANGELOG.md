# Changelog

## Unreleased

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
