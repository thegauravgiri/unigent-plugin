# Plan
1. scripts/close.sh: `unigent close <project> [session] [--finished] [--list]`. One place for the rules; stops with
   `claude stop` only (conversation, worktree, branch kept); ledger row `closed`. e2e checks.
2. Panel: rows labelled by task, finished ones dimmed; detail actions x (Close session) and f (Close finished
   sessions), availability and reasons read from `unigent close <project> --list`.
3. Owner addition (relayed by the orchestrator): confirm y/n for every session, also one by one inside
   "Close finished". No delete of any kind.
4. Panel tests, frames, both suites, merge origin/main, result and handoff.
