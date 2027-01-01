#!/usr/bin/env python3
"""unigent hooks, called by the thin .sh wrappers in this folder with the hook JSON on stdin.

  hook.py log-turn   Stop / SubagentStop / StopFailure (a turn ended by an API error): append the turn to projects/<name>/log.md; on a final task result
                     (a 'Status:' line) also write the ledger row, update the registry and queue the lesson.
  hook.py archive    SessionEnd: copy the transcript to history/<name>/.
  hook.py notify     Stop: macOS notification when a project session ends a task.
                     A turn that ended on a transient API/network error is not a question: while auto-resume
                     is on, scripts/autoresume.sh retries it with a backoff instead (see that script).
  hook.py waiting    PreToolUse(AskUserQuestion) and Notification: when a unigent task session asks the owner,
                     mark it needs-input and send a macOS notification (answer it from the orchestrator).
                     The Stop hook does the same for a turn that ends without a task result.
  hook.py sync <project> [session]   collect the files of its open sessions' tasks into their task homes.
  hook.py home <project> [session]   print the home folder of the latest task, or of that session's.
  hook.py interim <project> <session> <since> <why>
                     before the watchdog stops a session: keep the result.md written since <since> (epoch), else
                     write an interim one (Status: blocked) from the task folder and git; print which it did.

Only sessions whose working folder is a registered project (or unigent itself, for archive) are touched.
A hook must never break a session, so every path exits 0.
"""
import datetime
import functools
import json
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
from paths import home, canon, inside, locked, has_rules, local_rules  # noqa: E402
from notify import notify as _notify  # noqa: E402
try:
    ROOT = home()
except SystemExit:  # unigent not set up on this machine: hooks do nothing
    sys.exit(0)
import reg  # noqa: E402
import usage  # noqa: E402
import autoresume  # noqa: E402

MAX_LOG = 4000


def project_for(cwd):
    if inside(cwd, ROOT):
        return "_orchestrator", None
    _, _, _, rows = reg.load()
    best = None
    for r in rows:
        if inside(cwd, r["Path"]) and (best is None or len(canon(r["Path"])) > len(canon(best["Path"]))):
            best = r
    return (best["Project"], best) if best else (None, None)


SECRET = re.compile(
    r"(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|xox[abposr]-[A-Za-z0-9-]{10,}"
    r"|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"
    r"|-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----"
    r"|(?i:(?:password|passwd|secret|api[_-]?key|token|client[_-]?secret)\s*[:=]\s*)[\"']?[^\s\"']{8,})")


def scrub(text):
    """Mask credential-shaped strings before anything is written to logs, the registry or the inbox."""
    def mask(m):
        s = m.group(0)
        k = re.match(r"(?i)(password|passwd|secret|api[_-]?key|token|client[_-]?secret)\s*[:=]\s*", s)
        return (k.group(0) if k else "") + "[REDACTED]"
    return SECRET.sub(mask, text or "")


def field(text, name):
    """Value of a "Name: value" line, tolerating markdown (**Name:** **value**, - Name: `value`)."""
    m = re.search(r"^[ \t>*_-]*" + re.escape(name) + r"[*_]*\s*:[*_]*\s*(.+)$", text, re.M | re.I)
    return m.group(1).strip().strip("*_`").strip() if m else ""


def is_result(msg):
    return bool(re.match(r"(done|blocked|needs[ -]input)\b", field(msg, "Status"), re.I))


def outcome(msg):
    s = field(msg, "Status").lower()
    return "done" if s.startswith("done") else "blocked" if s.startswith("blocked") else "needs-input"


def set_registry(name, sid, **cols):
    """Write columns to that session's record: the row, or one of the project's other open sessions."""
    pairs = [(k.replace("_", " "), v) for k, v in cols.items()]
    with locked(reg.LOCK):
        lines, hi, end, rows = reg.load()
        r = reg.find(rows, name)
        if r:
            reg.update(lines, hi, end, rows, r, sid, pairs)


TASK_FILES = ("plan.md", "critique.md", "research.md", "verify.md", "design.md", "progress.md", "result.md", "handoff.md", "branch.txt")
ALIASES = {"result.md": ("task-result.md", "result-format.md"), "handoff.md": ("handoff-format.md",)}


@functools.lru_cache(maxsize=None)
def common_dir(path):
    """git's common dir for a project, or "". Asked once per process: status needs it for every session."""
    r = subprocess.run(["git", "-C", path, "rev-parse", "--git-common-dir"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def task_home(path, tid):
    """Mirror of lib.sh task_home: the clone's <git common dir>/unigent/tasks/<id>, or .agent/tasks/<id>."""
    common = common_dir(path)
    if common:
        if not os.path.isabs(common):
            common = os.path.join(path, common)
        return os.path.join(os.path.realpath(common), "unigent", "tasks", tid)
    return os.path.join(path, ".agent", "tasks", tid)


def records_files(row, src):
    """The files of a worktree's task folder that belong in the task home. With Records local that folder is never
    committed, so everything in it is collected (scripts and notes too), except brief copies."""
    if reg.side_get(row["Project"], "Records") != "local":
        return TASK_FILES
    extra = [os.path.relpath(os.path.join(d, f), src) for d, _, files in os.walk(src) for f in files]
    return list(TASK_FILES) + [n for n in extra if n not in TASK_FILES and not re.match(r"brief.*\.md$", n)]


def awaiting_activation(row):
    """A local bootstrap wrote the project's CLAUDE.local.md: the project stays dormant until the owner has read
    it and run `onboard --activate`, as it would while a committed CLAUDE.md is unmerged."""
    try:
        with open(os.path.join(task_home(row["Path"], row["Task ID"]), "local-guide"), encoding="utf-8") as f:
            return "activated" not in f.read() and row.get("Status") != "idle"
    except OSError:
        return False


def place_local_guide(row, wt, home):
    """Local bootstrap: the session writes CLAUDE.local.md in its worktree, where it would be lost with it, so it
    is copied to the project root. Text the owner put there or changed is never overwritten."""
    new, kept = os.path.join(wt, "CLAUDE.local.md"), os.path.join(home, "CLAUDE.local.md")
    target = os.path.join(row["Path"], "CLAUDE.local.md")
    if not os.path.isfile(os.path.join(home, "local-guide")) or os.path.islink(new) or not local_rules(wt):
        return

    def read(p):
        try:
            with open(p, "rb") as f:
                return f.read().replace(b"\r\n", b"\n")
        except OSError:
            return None

    body, old, last = read(new), read(target), read(kept)
    if body == last:
        return
    shutil.copyfile(new, kept)
    if old is not None and local_rules(row["Path"]):
        if last is None or not old.startswith(last.rstrip(b"\n")):
            return
        imports = old[len(last.rstrip(b"\n")):]   # lines added since, such as a group import
    else:
        imports = old or b""
    if os.path.islink(target):
        return
    with open(target, "wb") as f:
        f.write(body.rstrip(b"\n") + b"\n" + (imports.strip(b"\n") + b"\n" if imports.strip() else b""))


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
        names = list(records_files(row, src))
        proof = os.path.join(src, "proof")   # never committed, so it is collected in both Records modes
        if os.path.isdir(proof) and not os.path.islink(proof):
            names += [os.path.join("proof", f) for f in sorted(os.listdir(proof))
                      if os.path.join("proof", f) not in names]
        for name in names:
            if os.path.islink(os.path.join(src, name)):
                continue   # a copy would turn it into a regular file before anything checks it
            a, b = os.path.join(src, name), os.path.join(home, name)
            if not os.path.isfile(a) and name in ALIASES:  # a session that named it after the template
                a = next((os.path.join(src, x) for x in ALIASES[name] if os.path.isfile(os.path.join(src, x))), a)
            if os.path.isfile(a) and (not os.path.isfile(b) or os.path.getmtime(a) > os.path.getmtime(b)):
                os.makedirs(os.path.dirname(b), exist_ok=True)
                shutil.copy2(a, b)
        if wt and not os.path.isfile(os.path.join(home, "branch.txt")):
            # the session did not record its branch: take it from the worktree (never a detached HEAD)
            r = subprocess.run(["git", "-C", wt, "rev-parse", "--abbrev-ref", "HEAD"], capture_output=True, text=True)
            br = r.stdout.strip() if r.returncode == 0 else ""
            if br and br != "HEAD":
                with open(os.path.join(home, "branch.txt"), "w", encoding="utf-8", newline="\n") as f:
                    f.write(br + "\n")
        if wt:
            place_local_guide(row, wt, home)
            with open(os.path.join(home, "worktree.txt"), "w", encoding="utf-8", newline="\n") as f:
                f.write(wt + "\n")


def critique_counts(row):
    """Ledger form of critique.md's count line ("Blocking: 3 · accepted: 2 · plan changed: yes"), or ""."""
    try:
        with open(os.path.join(task_home(row["Path"], row["Task ID"]), "critique.md"), encoding="utf-8", errors="replace") as f:
            text = f.readline()   # only the first line, so an issue's text is never read as counts
    except OSError:
        return ""
    m = re.search(r"Blocking\W+(\d+)\W+accepted\W+(\d+)\W+plan changed\W+(yes|no)\b", text, re.I)
    return f"blocking={m.group(1)} accepted={m.group(2)} changed={m.group(3).lower()}" if m else ""


def log_turn(data):
    name, row = project_for(data.get("cwd") or os.getcwd())
    if not row:
        return
    msg = scrub((data.get("last_assistant_message") or "").strip())
    event = data.get("hook_event_name", "Stop")
    sid = (data.get("session_id") or "")[:8]
    row = reg.view(row, sid)
    now = datetime.datetime.now()
    d = os.path.join(ROOT, "projects", name)
    os.makedirs(d, exist_ok=True)
    body = msg if len(msg) <= MAX_LOG else msg[:MAX_LOG] + "\n…(truncated)"
    with open(os.path.join(d, "log.md"), "a", encoding="utf-8", newline="\n") as f:
        f.write(f"\n## {now:%Y-%m-%d %H:%M} · {event} · {sid}\n\n{body or '(no message)'}\n")

    if row["Session"] == sid:
        sync_task(row)
    if event == "StopFailure":
        if row["Session"] == sid:
            api_error(data, row, name, sid, msg)
        return
    if event == "Stop" and row["Session"] == sid and failed_turn(data, row):
        start_autoresume(name, sid, msg)
        return
    if event != "Stop" or not is_result(msg) or row["Session"] != sid:
        return
    out = outcome(msg)
    start = f"| {now:%Y-%m-%d} | {now:%H:%M} | {row['Task ID']} | {name} | {row['Level']} | - |"
    counts = critique_counts(row)
    with open(os.path.join(ROOT, "ledger.md"), "a", encoding="utf-8", newline="\n") as f:
        if counts:
            f.write(f"{start} critique | {counts} |\n")
        f.write(f"{start} finished | {out} |\n")
    summary = field(msg, "Summary")[:80] or row["Last task"]
    status = ("idle" if has_rules(row["Path"]) else "dormant") if out == "done" else "needs-input"
    if status == "idle" and awaiting_activation(row):
        status = "dormant"
    set_registry(name, sid, Status=status, Last_task=summary)
    lesson = field(msg, "Lesson candidate")
    if lesson and not re.match(r"^(<|none|n/?a|-|—)", lesson, re.I):
        with open(os.path.join(ROOT, "knowledge", "inbox.md"), "a", encoding="utf-8", newline="\n") as f:
            f.write(f"- [ ] {now:%Y-%m-%d} · {name} · {row['Task ID']} · {lesson} "
                    f"(evidence: {task_home(row['Path'], row['Task ID'])}/result.md)\n")
    usage.record(ROOT, row["Task ID"], "finished")   # last, so a failure here costs nothing else


def interim(row, sid, since, why):
    """What the owner finds after a watchdog stop: the session's own result, or what can be seen from outside.
    Only file names, the branch and counts: nothing is read from the conversation."""
    tid = row.get("Task ID", "-")
    if tid in ("-", "") or row["Session"] != sid:
        return ""
    sync_task(row)
    home = task_home(row["Path"], tid)
    result = os.path.join(home, "result.md")
    if os.path.isfile(result) and os.path.getmtime(result) >= since:
        with open(result, encoding="utf-8", errors="replace") as f:
            if is_result(f.read()):
                return "result.md kept"
    os.makedirs(home, exist_ok=True)
    if os.path.isfile(result):  # an earlier turn's: still wanted, but it does not describe this one
        os.replace(result, os.path.join(home, "result-previous.md"))

    def first(name):
        try:
            with open(os.path.join(home, name), encoding="utf-8", errors="replace") as f:
                return f.readline().strip()
        except OSError:
            return ""

    def git(*args):
        r = subprocess.run(["git", "-C", wt] + list(args), capture_output=True, text=True)
        return r.stdout.rstrip() if r.returncode == 0 else ""

    wt = first("worktree.txt")
    wt = wt if os.path.isdir(wt) else row["Path"]
    branch = first("branch.txt") or git("rev-parse", "--abbrev-ref", "HEAD")
    changed = [line[3:] for line in git("status", "--porcelain").splitlines()]
    base = row.get("Base", "-")
    base = "origin/" + base if base not in ("-", "") else "origin/HEAD"
    ahead = git("rev-list", "--count", base + "..HEAD")
    found = [n for n in TASK_FILES if n != "result.md" and os.path.isfile(os.path.join(home, n))]
    more = f" and {len(changed) - 15} more" if len(changed) > 15 else ""
    lines = [
        "# Task result",
        "Status: blocked",
        "Interim: written by the watchdog, not by the session",
        f"Summary: The watchdog stopped session {sid} ({why}) before it wrote a result.",
        f"Evidence: task files: {', '.join(found) or 'none'}; commits ahead of {base}: {ahead or 'unknown'}; "
        f"uncommitted files: {len(changed)}",
        f"Files changed: {', '.join(changed[:15]) + more if changed else 'none uncommitted'}",
        f"Branch: {branch if branch and branch != 'HEAD' else 'none'}",
        f"Open questions: none",
        f"Next step: reply to resume it (the conversation is kept), or look at {wt}",
    ]
    with open(result, "w", encoding="utf-8", newline="\n") as f:
        f.write(scrub("\n".join(lines) + "\n"))
    return "interim result.md written"


def failed_turn(data, row):
    """The turn ended on a transient API/network error, not on a result or a question, and auto-resume is on.
    Never for a paused session, and not while a helper still runs (the lead continues by itself then)."""
    msg = data.get("last_assistant_message") or ""
    if is_result(msg) or row["Status"] == "paused" or not autoresume.is_transient(msg) or not autoresume.enabled():
        return False
    return not helper_running(data)


def helper_running(data):
    return any(isinstance(t, dict) and t.get("type") == "subagent" and t.get("status", "running") in ("running", "pending")
               for t in data.get("background_tasks") or [])


def api_error(data, row, name, sid, msg):
    """The turn ended on an API error (StopFailure runs instead of Stop). Retry it when it is transient; else
    mark the project failed, so it is never left "working" with nothing running."""
    if row["Status"] == "paused" or helper_running(data):
        return
    transient = autoresume.is_transient(msg)
    if transient and autoresume.enabled():
        start_autoresume(name, sid, msg)
        return
    kind = re.sub(r"[^a-z0-9_]", "", str(data.get("error") or "").lower()) or "unknown"
    why = "auto-resume off" if transient else "not transient"
    now = datetime.datetime.now()
    with open(os.path.join(ROOT, "ledger.md"), "a", encoding="utf-8", newline="\n") as f:
        f.write(f"| {now:%Y-%m-%d} | {now:%H:%M} | {row['Task ID']} | {name} | {row['Level']} | - | turn-failed | {kind}, {why} |\n")
    set_registry(name, sid, Status="failed")
    _notify("unigent", f"{name} stopped on an API error ({why}). Reply to it to continue.".replace('"', ""))


def start_autoresume(name, sid, msg):
    """Hand the retry to a detached worker: it waits minutes, far longer than a hook may run."""
    script = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(__file__))), "autoresume.sh")
    env = dict(os.environ, UNIGENT_HOME=ROOT)
    subprocess.Popen(["bash", script, name, sid, autoresume.kind(msg)], env=env, stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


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
    row = reg.view(row, (data.get("session_id") or "")[:8])
    if not is_result(msg):
        # A lead that ends its turn while a subagent runs is not asking anything: it continues by itself when
        # the helper reports, and this hook runs again then. Only a running subagent counts: a dev server left in
        # the background never ends, and neither that nor a finished helper may hide a question.
        if helper_running(data):
            return
        # a unigent task session ending its turn without a result is waiting for the owner,
        # unless the turn failed on a network error: the auto-resume worker owns that case
        if row["Session"] == (data.get("session_id") or "")[:8] and not failed_turn(data, row):
            waiting(data)
        return
    text = f"{name}: task {outcome(msg)}".replace('"', "")
    _notify("unigent", text)


# Notifications that mean the owner has to act. The others include idle_prompt, sent about a minute after any
# turn ends, which used to mark a finished task as waiting again.
# A notification with no type (an older Claude Code) still counts: a false alarm costs less than a missed prompt.
ASKS = ("permission_prompt", "elicitation_dialog", "elicitation_url_dialog", None)


def waiting(data):
    if data.get("hook_event_name") == "Notification" and data.get("notification_type") not in ASKS:
        return
    name, row = project_for(data.get("cwd") or os.getcwd())
    sid = (data.get("session_id") or "")[:8]
    row = row and reg.view(row, sid)
    if not row or row["Session"] != sid or row["Status"] == "paused":
        return  # a paused session was stopped on purpose; nothing is waiting
    set_registry(name, sid, Status="needs-input")
    text = f"{name} is waiting for you. Answer it in the unigent session.".replace('"', "")
    _notify("unigent", text)


def main():
    try:
        if sys.argv[1] == "interim":
            r = reg.find(reg.load()[3], sys.argv[2])
            if r:
                print(interim(reg.view(r, sys.argv[3]), sys.argv[3], float(sys.argv[4]), sys.argv[5]))
            return
        if sys.argv[1] in ("sync", "home"):
            r = reg.find(reg.load()[3], sys.argv[2])
            sel = sys.argv[3] if len(sys.argv) > 3 else ""
            if r and sys.argv[1] == "sync":
                for x in ([reg.view(r, sel)] if sel else reg.records(r)):
                    sync_task(x)
            elif r:
                r = reg.view(r, sel)
                if r["Task ID"] != "-":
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
