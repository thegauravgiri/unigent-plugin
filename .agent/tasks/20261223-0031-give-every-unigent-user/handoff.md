# Handoff
Goal: Give each user a preferences file in their home, first used to pick the git-host account for push and pr.
Done:
- `<home>/prefs.md`, lines `<key> <scope>=<name>: <value>`; keys gh-account, glab-account, az-account; scopes project > group > owner. No file or default shipped.
- `unigent prefs [show|set|unset|path]`; `use_account` in scripts/lib.sh called by push.sh and pr.sh before fetch and push.
- Orchestrator rules (Preferences section, onboarding step), README, docs/spec.md, push/pr commands, `unigent prefs` allowed in the home permissions template.
- e2e checks with placeholder accounts and stub gh/glab/az. Merged origin/main (already up to date).
Next: release when wanted.
Files touched: see result.md.
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`; negatives are the "negative:" checks in the preferences section at the end.
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- One Markdown file with scope in the line (not `prefs/`): easy to read and hand-edit.
- gh is switched and the switch stays; dry run never switches.
- HTTPS remotes with a gh preference use gh's credential helper for fetch and push, so another stored git login cannot be used.
- glab and az only compare and say how to sign in (no equivalent per-host switch).
- Fail closed: missing CLI, token env override, credentials in the URL, unknown host with a matching preference, or an unreadable account line all stop before pushing.
Limits:
- SSH: the key decides; a note is printed. Verifying the key's account would need a network login probe per host.
- SSH host aliases (git@github-work:...) are unknown hosts: with a matching preference push/pr stop.
- glab/az do not control git's HTTPS login; `az devops login` stored tokens are not detected.
- Not tried against real accounts: only stubs. `gh config get -h <host> user` was checked on gh 2.101.0 with a throwaway config; `gh auth switch` needs gh 2.40 or later.
- CLAUDE.md still says "131 checks" for e2e (was already stale).
Open questions:
- none
