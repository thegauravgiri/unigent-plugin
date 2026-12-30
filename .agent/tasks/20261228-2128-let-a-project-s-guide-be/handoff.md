# Handoff
Goal: let a project's guide be a git-ignored CLAUDE.local.md.
Done:
- has_rules (lib.sh) and its Python twin (paths.py, used by discover and the hook) accept CLAUDE.local.md, at the root or the workspace parent.
- dispatch: --bootstrap --local, automatic with Records local; info/exclude entry; the prompt names the file when it is the only guide.
- Local bootstrap: the session writes it in its worktree, sync copies it to the project root; dormant until --activate.
- Spec, README, orchestrator rules, 15 e2e checks.
Next:
- Release (CHANGELOG, version) only when the owner asks.
- Pre-existing, not changed: onboard.sh wire_group and --set-group drop old group imports only when the line contains "/unigent/groups/", so with a home elsewhere (or ~/.config/unigent/home) a group change leaves the old import.
Files touched: see the commit.
How to verify:
- env -i HOME="$(mktemp -d)" PATH=/opt/homebrew/bin:/usr/bin:/bin bash tests/e2e.sh   (checks named "local guide:")
- Negative: "local guide: none is still refused" and "a group import alone is not rules".
Decisions:
- A CLAUDE.local.md holding only unigent's group @import is not rules: unigent writes that line itself.
- The bootstrap session cannot leave the file in its worktree (cleanup removes it), so sync copies it out; text the owner put there or changed is never overwritten.
- A local bootstrap does not activate the project by finishing: the owner reads the file first, as with a merge.
- The worktree check: e2e proves the layout (worktree under the project, file not copied); actual loading was checked by hand with `claude -p` in a throwaway repo, since the suite stubs claude.
- The task ran past its time budget (the watchdog stopped it once, mostly waiting on repeated full e2e runs).
- Dev mode pointed at this worktree at the previous task; if still on, these changes are already live on this machine.
- Real project name removed from the committed brief copies.
Open questions: none
