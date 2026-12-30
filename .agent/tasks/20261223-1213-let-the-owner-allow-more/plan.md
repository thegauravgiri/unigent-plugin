# Plan
1. Settings (lib.sh): `project_slots` (<home>/project-slots, 1-3, default 1) and `max_working` (<home>/max-working, 1-4, default 2); any other value = default. Effective slots = 1 with a Work branch or no git commit.
2. Records (reg.py): the registry row stays the latest dispatched session; other open sessions live in projects/<name>/sessions (session, task, level, status, paused). New: records, sessions, sget, sset, park, drop, view. `reg get` unchanged.
3. dispatch: caps from settings, per-project slot count over all records, reuse/--resume/--sent per record (--session), unique task ID, park the replaced record when slots > 1.
4. pause, reply, close, cleanup, watchdog, autoresume, status, hooks, questions: find the record by session/task ID; several candidates = ask which, never guess.
5. Panel: read the sessions file, per-session isCurrent/status, pass --session, surface a waiting second session.
6. e2e checks (incl. default negative and Work branch), panel test, docs, README, orchestrator rules.
