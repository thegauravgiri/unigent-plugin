# Plan
1. reg.py: `Records local|commit` side file (projects/<name>/records, like Work), default commit.
2. lib.sh: records_local, sync of the info/exclude `.agent/` entry (marked, removed again in commit mode), guard flag.
3. dispatch.sh: local-mode WORKSPACE text; commit-mode text unchanged.
4. guard.py: in local mode refuse `git add` / `git commit` that would put added or changed `.agent/` paths in a commit.
5. hook.py: in local mode sync the whole task folder to the task home (brief copies excluded).
6. e2e checks for both modes; spec.md, orchestrator.md, README line.

Deviation to confirm: Write/Edit on <git common dir> is refused in a worktree session, so local-mode sessions write to
the excluded .agent/tasks/<id>/ (never committed) and unigent copies it to the task home.
