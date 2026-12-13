#!/usr/bin/env python3
"""unigent hooks, called by the thin .sh wrappers in this folder with the hook JSON on stdin.

  hook.py log-turn   Stop / SubagentStop: append the turn to projects/<name>/log.md; on a final task result
                     (a 'Status:' line) also write the ledger row, update the registry and queue the lesson.
  hook.py archive    SessionEnd: copy the transcript to history/<name>/.
  hook.py notify     Stop: macOS notification when a project session ends a task.
  hook.py waiting    PreToolUse(AskUserQuestion) and Notification: when a unigent task session asks the owner,
                     mark it needs-input and send a macOS notification (answer it from the orchestrator).
                     The Stop hook does the same for a turn that ends without a task result.
  hook.py sync <project>   collect a task's files into its task home (used by status.sh).
  hook.py home <project>   print the latest task's home folder.

Only sessions whose working folder is a registered project (or unigent itself, for archive) are touched.
A hook must never break a session, so every path exits 0.
"""
import datetime
import json
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
from paths import home  # noqa: E402
try:
    ROOT = home()
except SystemExit:  # unigent not set up on this machine: hooks do nothing
    sys.exit(0)
import reg  # noqa: E402

MAX_LOG = 4000


def project_for(cwd):
    cwd = os.path.realpath(cwd)
    root = os.path.realpath(ROOT)
    if cwd == root or cwd.startswith(root + os.sep):
        return "_orchestrator", None
    _, _, _, rows = reg.load()
    best = None
    for r in rows:
        p = os.path.realpath(r["Path"])
        if (cwd == p or cwd.startswith(p + os.sep)) and (best is None or len(p) > len(os.path.realpath(best["Path"]))):
            best = r
    return (best["Project"], best) if best else (None, None)


def field(text, name):
    """Value of a "Name: value" line, tolerating markdown (**Name:** **value**, - Name: `value`)."""
    m = re.search(r"^[ \t>*_-]*" + re.escape(name) + r"[*_]*\s*:[*_]*\s*(.+)$", text, re.M | re.I)
    return m.group(1).strip().strip("*_`").strip() if m else ""


def is_result(msg):
    return bool(re.match(r"(done|blocked|needs[ -]input)\b", field(msg, "Status"), re.I))


def outcome(msg):
    s = field(msg, "Status").lower()
    return "done" if s.startswith("done") else "blocked" if s.startswith("blocked") else "needs-input"


def set_registry(name, **cols):
    args = ["reg.py", "set", name] + [f"{k.replace('_', ' ')}={v}" for k, v in cols.items()]
    with open(reg.LOCK, "w") as lk:
        import fcntl
        fcntl.flock(lk, fcntl.LOCK_EX)
        lines, hi, end, rows = reg.load()
        r = reg.find(rows, name)
        if not r:
            return
        for kv in args[3:]:
            k, _, v = kv.partition("=")
            r[k] = reg.clean(v)
        r["Updated"] = datetime.date.today().isoformat()
        reg.save(lines, hi, end, rows)


TASK_FILES = ("plan.md", "research.md", "verify.md", "design.md", "result.md", "handoff.md")


def task_home(path, tid):
    """Mirror of lib.sh task_home: the clone's <git common dir>/unigent/tasks/<id>, or .agent/tasks/<id>."""
    r = subprocess.run(["git", "-C", path, "rev-parse", "--git-common-dir"], capture_output=True, text=True)
    if r.returncode == 0 and r.stdout.strip():
        common = r.stdout.strip()
        if not os.path.isabs(common):
            common = os.path.join(path, common)
        return os.path.join(os.path.realpath(common), "unigent", "tasks", tid)
    return os.path.join(path, ".agent", "tasks", tid)


def sync_task(row):
    """Collect a task's files into its task home: from the worktrees sessions commit in (before the merge)
    and from the main checkout's .agent/tasks/<id> (after it). Newer files win."""
    tid = row.get("Task ID", "-")
    if tid in ("-", ""):
        return
    home = task_home(row["Path"], tid)
    if home == os.path.join(row["Path"], ".agent", "tasks", tid):
        return  # not a git repo: sessions write to the task home directly
    sources = [(os.path.join(row["Path"], ".agent", "tasks", tid), None)]
    wt_root = os.path.join(row["Path"], ".claude", "worktrees")
    if os.path.isdir(wt_root):
        sources += [(os.path.join(wt_root, wt, ".agent", "tasks", tid), os.path.join(wt_root, wt))
                    for wt in sorted(os.listdir(wt_root))]
    for src, wt in sources:
        if not os.path.isdir(src):
            continue
        os.makedirs(home, exist_ok=True)
        for name in TASK_FILES:
            a, b = os.path.join(src, name), os.path.join(home, name)
            if os.path.isfile(a) and (not os.path.isfile(b) or os.path.getmtime(a) > os.path.getmtime(b)):
                shutil.copy2(a, b)
        if wt:
            with open(os.path.join(home, "worktree.txt"), "w") as f:
                f.write(wt + "\n")


def log_turn(data):
    name, row = project_for(data.get("cwd") or os.getcwd())
    if not row:
        return
    msg = (data.get("last_assistant_message") or "").strip()
    event = data.get("hook_event_name", "Stop")
    sid = (data.get("session_id") or "")[:8]
    now = datetime.datetime.now()
    d = os.path.join(ROOT, "projects", name)
    os.makedirs(d, exist_ok=True)
    body = msg if len(msg) <= MAX_LOG else msg[:MAX_LOG] + "\n…(truncated)"
    with open(os.path.join(d, "log.md"), "a", encoding="utf-8") as f:
        f.write(f"\n## {now:%Y-%m-%d %H:%M} · {event} · {sid}\n\n{body or '(no message)'}\n")

    if row["Session"] == sid:
        sync_task(row)
    if event != "Stop" or not is_result(msg) or row["Session"] != sid:
        return
    out = outcome(msg)
    with open(os.path.join(ROOT, "ledger.md"), "a", encoding="utf-8") as f:
        f.write(f"| {now:%Y-%m-%d} | {now:%H:%M} | {row['Task ID']} | {name} | {row['Level']} | - | finished | {out} |\n")
    summary = field(msg, "Summary")[:80] or row["Last task"]
    up = os.path.dirname(row["Path"])
    ready = any(os.path.isfile(os.path.join(row["Path"], f)) for f in ("CLAUDE.md", "AGENTS.md")) or (
        not os.path.isdir(os.path.join(up, ".git")) and any(os.path.isfile(os.path.join(up, f)) for f in ("CLAUDE.md", "AGENTS.md")))
    status = ("idle" if ready else "dormant") if out == "done" else "needs-input"
    set_registry(name, Status=status, Last_task=summary)
    lesson = field(msg, "Lesson candidate")
    if lesson and not re.match(r"^(<|none|n/?a|-|—)", lesson, re.I):
        with open(os.path.join(ROOT, "knowledge", "inbox.md"), "a", encoding="utf-8") as f:
            f.write(f"- [ ] {now:%Y-%m-%d} · {name} · {row['Task ID']} · {lesson} "
                    f"(evidence: {task_home(row['Path'], row['Task ID'])}/result.md)\n")


def archive(data):
    name, _ = project_for(data.get("cwd") or os.getcwd())
    tp = data.get("transcript_path")
    if not name or not tp or not os.path.isfile(tp):
        return
    d = os.path.join(ROOT, "history", name)
    os.makedirs(d, exist_ok=True)
    sid = data.get("session_id") or os.path.splitext(os.path.basename(tp))[0]
    shutil.copy2(tp, os.path.join(d, f"{datetime.date.today():%Y-%m-%d}-{sid}.jsonl"))


def notify(data):
    name, row = project_for(data.get("cwd") or os.getcwd())
    msg = data.get("last_assistant_message") or ""
    if not row:
        return
    if not is_result(msg):
        # a unigent task session ending its turn without a result is waiting for the owner
        if row["Session"] == (data.get("session_id") or "")[:8]:
            waiting(data)
        return
    text = f"{name}: task {outcome(msg)}".replace('"', "")
    subprocess.run(["osascript", "-e", f'display notification "{text}" with title "unigent"'],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)


def waiting(data):
    name, row = project_for(data.get("cwd") or os.getcwd())
    sid = (data.get("session_id") or "")[:8]
    if not row or row["Session"] != sid:
        return
    set_registry(name, Status="needs-input")
    text = f"{name} is waiting for you. Answer it in the unigent session.".replace('"', "")
    subprocess.run(["osascript", "-e", f'display notification "{text}" with title "unigent"'],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)


def main():
    try:
        if sys.argv[1] in ("sync", "home"):
            r = reg.find(reg.load()[3], sys.argv[2])
            if r and sys.argv[1] == "sync":
                sync_task(r)
            elif r and r["Task ID"] != "-":
                print(task_home(r["Path"], r["Task ID"]))
            return
        data = json.load(sys.stdin)
        {"log-turn": log_turn, "archive": archive, "notify": notify, "waiting": waiting}[sys.argv[1]](data)
    except Exception as e:  # never break the session; leave a trace for debugging
        try:
            with open(os.path.join(ROOT, "history", "hook-errors.log"), "a") as f:
                f.write(f"{datetime.datetime.now():%F %T} {sys.argv[1:]} {type(e).__name__}: {e}\n")
        except Exception:
            pass
    sys.exit(0)


if __name__ == "__main__":
    main()
