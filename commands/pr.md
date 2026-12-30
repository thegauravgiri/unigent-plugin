---
description: Push a task branch and open a pull request into the project's Base (any git host)
argument-hint: "<project> [branch] [--title T] [--body-file F]"
allowed-tools: Bash
---
The owner asked for a pull request: $ARGUMENTS

1. Run `unigent pr $ARGUMENTS --dry-run` and show the branch, remote, target, title and commits, and, when listed, the screenshot files: uploading publishes them to the pull request (`--no-proof` skips it). The PDF named there stays on this machine for the owner to review. The target comes from the registry's Base column; never name one from memory.
2. Then run it again without `--dry-run`. Claude Code asks the owner to confirm. Report the pull request id/URL and whether it merges cleanly, or the conflicting files.
When the output has an `account:` line, pass it on with any `note:` under it. If it stops because the account is not signed in, report that; do not log in or push another way.
If the dry run refuses (shared branch, nothing new, remote ahead), report why and stop.
