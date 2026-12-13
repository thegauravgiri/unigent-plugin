# unigent

One Claude Code session you talk to (the orchestrator) that routes work to background sessions, one per project. It keeps a registry and ledger, picks the cheapest escalation level (L0 to L3), enforces usage caps and budgets, brings task sessions' questions to you, and pushes branches only when you ask.

Requires Claude Code with background sessions (`claude --bg`), git and python3. Tested on macOS.

## Install

```
/plugin marketplace add thegauravgiri/unigent-plugin
/plugin install unigent@unigent
/unigent:setup            # creates ~/unigent (or pass a folder) and links it to the plugin
```

Then open the orchestrator with `~/unigent/scripts/start.sh`, accept the trust prompt, and run `/unigent:onboard`.

## How it is split

- **The plugin (this repo):** scripts, hooks, role subagents (`unigent:researcher`, `verifier`, `builder`, `designer`), templates, the orchestrator rules (`templates/orchestrator.md`) and slash commands.
- **Your home folder (private):** `registry.md`, `ledger.md`, `briefs/`, `knowledge/`, `groups/`, `history/`. It will hold project names and paths, so keep it in a private repo if you version it. Its `scripts/` and `templates/` are links into the installed plugin, refreshed at every session start.

## Commands

| Command | Does |
| --- | --- |
| `/unigent:setup [folder]` | one-time setup on a machine |
| `/unigent:status` | state of every project, waiting questions, queue |
| `/unigent:task <request>` | route a request to a project session |
| `/unigent:onboard [selection]` | find and register projects |
| `/unigent:questions` / `/unigent:reply <project> <answer>` | see and answer what task sessions ask |
| `/unigent:push <project> [branch]` | push a task branch after showing what goes out |
| `/unigent:cleanup [project]` | remove finished sessions and merged worktrees |
| `/unigent:mode [green\|amber\|red\|freeze]` / `/unigent:queue` | usage mode and queued work |

In the orchestrator session you can also just ask in plain words.

## Rules it keeps

- Sessions never push, deploy or delete on their own; pushes go through `/unigent:push` on your request, never forced, never to shared branches.
- Work in git repos happens on worktree branches; task records are committed with the work; no AI co-author trailers.
- Only the project owner grants Claude Code workspace trust.

Design: `docs/spec.md`.

## Changing the plugin

Test a change before publishing it:

```
cd ~/Developer/unigent-plugin          # your local checkout
scripts/dev-mode.sh on                 # Claude Code now runs this checkout, unpushed edits included
# edit, restart the orchestrator, try a small task on a sandbox project
scripts/dev-mode.sh off                # back to the published GitHub version
```

To publish: raise `version` in `.claude-plugin/plugin.json`, commit, push, then `claude plugin update unigent@unigent`. `scripts/dev-mode.sh status` shows which copy is active.
