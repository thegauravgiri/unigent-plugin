# Plan
1. close.sh: when `claude stop` fails, ask lib.sh `session_gone` (listed entry, no live pid, session id in no process's arguments, `ps` readable). Gone: print "already stopped (stale entry): <id>", ledger `closed`, exit 0. Else die as before. Panel toasts that message. e2e: both cases.
2. Panel: extend the existing task detail (brief Goal/Done-when, result.md, question, sessions, ids/times). Open with `d` or a `[details]` marker on the selected task row; Esc/Backspace back.
3. Width: find the cap (types + live tmux run), remove ours; wrap task names onto indented lines.
4. typecheck, `claude plugin test .`, e2e; merge origin/main; result and handoff.
