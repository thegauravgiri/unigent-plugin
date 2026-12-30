# A home the size of a real one (sourced after common.sh and `unigent setup`, never run): 16 projects, 38 open
# sessions, 200 task folders. In it: working, waiting, paused, failed, stopped and finished sessions, projects with
# several sessions, a shared working branch, live changes and queued work.
python3 -I - "$HOME" "$UNIGENT_BIG_HOME" <<'PY'
import datetime, json, os, subprocess, sys

home, uhome = sys.argv[1], sys.argv[2]
today = datetime.date.today().isoformat()
git = lambda p, *a: subprocess.run(["git", "-C", p] + list(a), check=True, capture_output=True)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


# what the listing says about a session, what the registry held, and its task's result
KINDS = [("working", "working", None), ("blocked", "working", None), (None, "paused", None), ("failed", "working", None),
         ("stopped", "working", None), ("done", "working", "Status: done\nSummary: built it, naïve café " + "x" * 90),
         ("blocked", "failed", None), (None, "idle", "Status: done\nSummary: earlier work"),
         ("stopped", "needs-input", "Status: needs input\nSummary: which way"), ("working", "needs-input", None),
         (None, "working", None), ("done", "working", "Status: blocked\nSummary: no access")]
rows, agents, live, n = [], [], [], 0
for p in range(16):
    name = "proj%02d" % p
    path = os.path.join(os.path.realpath(home), "big", name)
    os.makedirs(path)
    git(path, "init", "-q", "-b", "main")
    write(os.path.join(path, "CLAUDE.md"), "rules\n")
    git(path, "add", "CLAUDE.md")
    git(path, "commit", "-qm", "init")
    tasks = os.path.join(path, ".git", "unigent", "tasks")
    open_ids = []
    for s in range(3 if p < 6 else 2):
        state, status, result = KINDS[5 if n == 24 else n % len(KINDS)]   # 24 is a project's row: its summary shows
        sid, tid = "b1%06d" % n, "20260101-%04d-task%d" % (n, n)
        session = "%s-%s-L%d" % (name, tid, 1 + n % 2)
        if state:
            a = {"kind": "background", "id": sid, "sessionId": sid + "-0000", "state": state, "name": session,
                 "status": "busy" if state == "working" else "idle", "cwd": path, "pid": 1000 + n}
            agents.append(a)
            if state in ("working", "blocked"):
                live.append(a)
        if result:
            write(os.path.join(tasks, tid, "result.md"), result + "\n")
        write(os.path.join(tasks, tid, "brief.md"), "Goal: big\n")
        open_ids.append([sid, tid, "L%d" % (1 + n % 2), status, today if status == "paused" else "-"])
        n += 1
    for t in range(12 + (p < 8) - len(open_ids)):   # finished tasks: 200 task folders in all
        d = os.path.join(tasks, "20251201-%04d-old%d" % (t, t))
        write(os.path.join(d, "brief.md"), "Goal: old\n%s" % ("Live change: yes\n" if t == 0 and p % 5 == 0 else ""))
        write(os.path.join(d, "result.md"), "Status: done\nSummary: old\n")
        if t == 0 and p % 5 == 0:
            write(os.path.join(d, "merged.txt"), "abcdef1234 2026-01-02 main\n")
    sid, tid, level, status, paused = open_ids[0]
    rows.append("| " + " | ".join([name, path, status, sid, "-", today, tid, level, "-", "claude", paused, "-"]) + " |")
    write(os.path.join(uhome, "projects", name, "sessions"), "".join("\t".join(r) + "\n" for r in open_ids[1:]))
write(os.path.join(uhome, "projects", "proj15", "work-branch"), "dev\n")
reg = os.path.join(uhome, "registry.md")
text = open(reg, encoding="utf-8").read().split("\n")
at = next(i for i, l in enumerate(text) if l.startswith("| Project |")) + 2
write(reg, "\n".join(text[:at] + rows + text[at:]))
write(os.path.join(uhome, "project-slots"), "3\n")
write(os.path.join(uhome, "queue.md"), "| 2026-01-01 | proj00 | later |\n")
write(os.path.join(home, "stub", "agents-all.json"), json.dumps(agents))
write(os.path.join(home, "stub", "agents.json"), json.dumps(live))
PY
