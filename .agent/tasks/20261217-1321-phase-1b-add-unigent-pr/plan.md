# Plan
1. scripts/pr.py: `host <url> <branch> <target>` (kind + web URLs, credentials stripped), `body <result.md> [handoff.md]` (title/body, secrets masked), `parse <kind> <json>` (PR id/url/merge status for gh, az, glab).
2. scripts/pr.sh: resolve branch (as push.sh), refuse shared branches, remote/target from registry Base, fetch, refuse if remote branch has commits the local lacks, list commits, --dry-run stops; existing open PR is reported; push (never force) then create via adapter; report id/URL + merge status; conflicting files via a throwaway merge in a temp worktree.
3. bin/unigent dispatch + help; commands/pr.md; templates (orchestrator rules, task-session prompt in dispatch.sh: merge origin/<base> before result); README, spec, CHANGELOG.
4. tests: stub gh/az/glab; hosts, no CLI, unknown host, existing PR, conflict, dry-run, shared refusal, negative (non-default Base).
5. Full e2e in throwaway HOME, syntax checks, merge origin/main? (base is local main; contained).
