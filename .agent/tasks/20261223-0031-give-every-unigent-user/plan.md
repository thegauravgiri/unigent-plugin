# Plan
1. scripts/prefs.py: `<home>/prefs.md`, lines `<cli>-account project=|group=|owner=<name>: <account>`; show/set/unset/path, plus `match` (which account for a project + remote). No defaults shipped. Unreadable account lines stop push/pr.
2. lib.sh `use_account`: gh switches and verifies; glab/az verify only and say how to log in. Stops on: not logged in, missing CLI, token env override, unknown host with a matching pref. https pushes use gh's credential helper.
3. push.sh / pr.sh call it before fetch and push; dry run only reports.
4. bin/unigent, orchestrator.md, README, docs/spec.md, commands, permissions.
5. e2e checks with placeholder accounts and stub CLIs.
