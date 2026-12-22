---
description: Push a project's task branch (shows what goes out first)
argument-hint: "<project> [branch]"
allowed-tools: Bash
---
The owner asked to push: $ARGUMENTS

1. Run `unigent push $ARGUMENTS --dry-run` and show the branch, remote and commits.
2. Then run it again without `--dry-run`. Claude Code asks the owner to confirm. Report the result in one line.
When the output has an `account:` line, pass it on with any `note:` under it. If it stops because the account is not signed in, report that; do not log in or push another way.
If the dry run refuses (shared branch, nothing new, remote ahead), report why and stop.
