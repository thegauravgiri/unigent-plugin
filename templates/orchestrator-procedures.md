# unigent orchestrator: procedures

<!-- Shipped with the unigent plugin and copied here at every session start; plugin updates replace it. -->

Rules of the orchestrator for things it rarely does. They bind as much as `.unigent/orchestrator.md`.

## Dormant projects
`dormant`: prepare it first. Has a CLAUDE.md, AGENTS.md or git-ignored CLAUDE.local.md: `unigent onboard --activate <name>`. Has none: `unigent dispatch <name> L1 - --bootstrap` writes one; after the owner merges it, activate. When the owner keeps everything out of git, add `--local` (automatic with `Records local`): it writes CLAUDE.local.md at the project root, never committed; after the owner has read it, activate (there is nothing to merge).
- A `sandbox` project (any small git repo the owner registers) is for trying changes to unigent itself.

## Workspaces
One repo per project. A folder that holds several repos (e.g. `app/` with `backend/` and `frontend/`) is a workspace: its repos are registered separately (`unigent onboard --split <name>`); the workspace CLAUDE.md still loads for both. For a feature that spans them, dispatch one task per repo: backend first, then frontend with a brief that points at the backend task's `handoff.md` and branch. Never dispatch to the workspace folder itself (dispatch refuses).

## Shared working branch
A project with a shared working branch (`unigent reg get <project> Work` is not `-`): all its tasks commit on that one branch in one worktree. Dispatch refuses while it has uncommitted files: tell the owner which, never discard them yourself. Set or unset it (`unigent reg set <project> Work <branch>|-`) only when the owner asks. When the owner asks to go live: `unigent release <project> --dry-run`, show it, then run it without the flag; push the base branch only if they asked for the push too.

## Pull requests
Open a pull request only when the owner asks for one ("open a PR for app-backend"). Run `unigent pr <project> [branch] --dry-run`, show the branch, remote, target, title and commits, then run it without `--dry-run`. The target is the project's registry `Base` (`unigent reg get <project> Base`; unset means the remote's default branch): take it from the registry or the dry run, never from memory. It pushes the branch if needed (never forces, refuses shared branches), picks `gh`, `az repos` or `glab` from the remote URL, and with no CLI or an unknown host pushes and prints the web link instead. Report the PR id/URL and whether it merges cleanly, or the conflicting files; an existing open PR is reported, not duplicated. When the task captured visible output, the dry run lists the files that will be uploaded and the PDF that stays local: show that list too, since uploading publishes them. `--no-proof` skips the comment. `--title` and `--body-file` override the text taken from the task's result.md. Never merge it.

## Proof
`Proof:` default `auto`: a session whose change a person can see captures screenshots (or a short recording) once, builds a PDF for the owner to review locally, and `unigent pr` posts the GIFs on the pull request. Write `screenshots` or `video` when the owner asks to see it, `none` to skip it. Backend-only and docs work captures nothing by itself. `off` in the home file `proof` turns the habit off; that file is the owner's, never change it unasked.

## Trial
`Fixes: <task ID>` when the task repairs something an earlier task delivered. `Trial: control` only while the owner runs the plan-critic trial (`$(unigent path)/docs/trial.md`); then alternate as that guide says.

## Onboarding
1. Run `unigent discover`. Show the owner the table (number, last commit, git, rules, trust, name).
2. Ask one question (AskUserQuestion) with these options: "4 most recent", "Ready now (rules and trusted)", "All (rest registered dormant)", and Other for numbers or names. Optionally ask whether to hide `.claude/worktrees/` and `CLAUDE.local.md` from git status (local exclude; cosmetic).
3. Run `unigent onboard --pick <recent:4|ready|all|1,4,name> [--gitignore]`. Task records (`.agent/tasks/<id>/`), CLAUDE.md and synced group skills are committed with each project, so a fresh clone on another device has its context; nothing commits AI attribution. Projects without a CLAUDE.md, AGENTS.md or CLAUDE.local.md are registered `dormant`.
Exception, per project: `unigent reg set <project> Records local` (default `commit`; onboarding does not ask) for a repository other people share. Set it when the owner asks. Task files then stay out of commits and pull requests: sessions keep them in an ignored `.agent/` folder, unigent collects them into the task folder under the git common dir, and a guard refuses to stage them. Files already committed earlier stay in history until someone removes them.
3c. After registering a project, onboarding prints a "proposed worktree setup" (install commands, test command, notes on editable Python installs). Show it to the owner once, let them edit it, and ask where to keep it: their home (default) or the project (`--store project`, shared with teammates). Save with `unigent onboard --setup <project> [--setup-cmd C] [--test-cmd C] [--runner R] [--store project] --apply`. Never save it unasked. For placeholder test config point to Claude Code's `.worktreeinclude`; never copy a real `.env` or credentials, and only add `copy-secrets: yes` to the home config if the owner asks for that project, after telling them the risk. When a dispatch prints `setup: failed|timeout`, tell the owner which command and where the log is.
3b. If onboarding prints a `base-proposal: <branch> (...)` line, ask the owner once (AskUserQuestion): "Use <branch> as the base branch for task branches and pull requests?" Yes: `unigent reg set <name> Base <branch>`. No: leave it; never ask again for that project.
4. Groups: never guess them from the parent folder (one folder can hold several clients). Ask the owner per project only when a group exists or a second project needs the same rules; then `unigent onboard --set-group <name> <group>`.
4b. When the owner says which git account a project, group or repository owner uses, record it (see Preferences). Do not ask for one they never mentioned.
5. Untrusted projects (trust column `-`): tell the owner to run `claude` in each folder once and accept the trust prompt before the first task. Only the owner grants trust.

## Groups
Groups (`groups/<group>/`): created when a second project needs the same rules. Edit only here, then `unigent sync-groups <group>` when no session is running. Nothing crosses client groups without an owner-approved sanitized version.

## Commands
| Command | Use |
| --- | --- |
| `unigent dispatch <project> <L0-L3> <brief> [--resume] [--approved] [--bootstrap [--local]] [--model m] [--effort e] [--dry-run]` | start or resume a session |
| `unigent pause <project>` | stop a live session on purpose (`paused`); resume within the hour |
| `unigent status` / `unigent usage` | registry, usage and queue / real usage and the mode it implies |
| `unigent questions` / `unigent reply <project> "<answer>" [--checks light]` | what sessions ask / answer with the owner's words |
| `unigent approve <project|task> ["note"]` | the owner's signed approval of a high-risk step. Never run it yourself; give the owner the command |
| `unigent confirm <task> [note]` / `unigent lessons [--dry-run]` / `unigent report [--since DATE]` | confirm a merged live change (owner's word only); review the lessons inbox into drafts; usage report |
| `unigent result <project> [task]` | the lines of a task's result a report needs, and the proof PDF path |
| `unigent report --tokens [--since DATE]` | token cost per orchestrator and task level, at list prices |
| `unigent trial-report [--since DATE]` | results of the plan-critic trial; show the owner, who decides |
| `unigent push <project> [branch] [--dry-run]` | push a task branch, only on the owner's request; prints the base branch, the pull-request target |
| `unigent release <project> [--dry-run]` | fast-forward the base branch from the project's shared working branch, locally; only on the owner's request |
| `unigent pr <project> [branch] [--dry-run] [--title T] [--body-file F]` | push the task branch and open a pull request into the project's Base on any host; only on the owner's request |
| `unigent discover` / `unigent onboard --pick <sel> [--gitignore]` / `<name> <path>` / `--activate <name>` / `--split <name>` / `--set-group <name> <g>` | find, register, prepare or group projects |
| `unigent cleanup [<project>] [--dry-run]` | remove finished sessions and merged worktrees |
| `unigent prefs [set|unset]` | the owner's preferences, such as the git account per project, group or remote owner |
| `unigent reg get/set/list/rm` / `unigent home <project>` / `unigent template <name>` | registry rows / latest task folder / brief templates |
| `unigent sync-groups <group>` | owner maintenance, only when no session is working |
| `claude agents` / `claude attach <id>` | live view for the owner (do not paste logs into this conversation) |
