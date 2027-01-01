#!/usr/bin/env python3
"""The Python side of status.sh, in one process: starting Python once per project and session made status take
seconds on a real home.

  status.py refresh|print|all <answered 0|1> <shell counts characters 0|1> [<project.session with a waiting auto-resume>...]

stdin: `claude agents --json --all`, a NUL, then `claude agents --json`.
refresh updates the registry from the sessions and task folders; print shows usage, the table and what follows it;
all does both. status.sh runs refresh and print apart only when it waits for its jobs in between.
A line starting with \\x1e asks status.sh to start an auto-resume worker; bash starts it, because only bash knows
how to (and only bash can check its pid on Git Bash). Run with `python3 -I`.
"""
import datetime
import glob
import json
import locale
import os
import re
import sys
import textwrap

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "hooks")]
import autoresume  # noqa: E402
import hook  # noqa: E402
import livechg  # noqa: E402
import reg  # noqa: E402
import usage  # noqa: E402
from paths import has_rules, home, locked  # noqa: E402

ROOT = home()
CHARS = False   # whether the shell's locale counts characters; Python cannot tell, it changes a C locale itself


def listing(text):
    """Sessions from `claude agents --json`, with the rule of normalize_agents in lib.sh; None when not a list."""
    try:
        data = json.loads(text)
    except ValueError:
        return None
    if not isinstance(data, list):
        return None
    for s in data:
        if s.get("kind") == "background" and s.get("state") == "working" and s.get("status") == "idle":
            s["state"] = "done"
    return data


def records(project=None):
    """One dict per session, the row's first (`reg.py records`)."""
    with locked(reg.LOCK):
        return [x for r in reg.load()[3] if project in (None, r["Project"]) for x in reg.records(r)]


def others():
    """Every record of a project after its first."""
    seen = set()
    for x in records():
        if x["Project"] in seen:
            yield x
        seen.add(x["Project"])


def sset(name, sid, *pairs):
    try:
        reg.main(["reg.py", "sset", name, sid] + list(pairs))
    except SystemExit:   # the session left the record meanwhile
        pass


def sync(name, sid):
    """`hook.py sync <project> <session>`: a failure is logged, never fatal."""
    try:
        r = reg.find(reg.load()[3], name)
        if r:
            hook.sync_task(reg.view(r, sid))
    except Exception as e:
        try:
            with open(os.path.join(ROOT, "history", "hook-errors.log"), "a") as f:
                f.write(f"{datetime.datetime.now():%F %T} {['sync', name, sid]} {type(e).__name__}: {e}\n")
        except OSError:
            pass


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace", newline="") as f:
            return f.read()
    except OSError:
        return ""


def line_value(text, name):
    """The first "Name: value" line, as status reads it (stricter than hook.field: no markdown)."""
    m = re.search(r"^" + name + r":[ \t\r\f\v]*(.*)$", text, re.M)
    return m.group(1) if m else ""


def cut80(s):
    """`cut -c1-80`: characters with BSD cut in a UTF-8 locale, bytes with GNU cut."""
    if sys.platform == "darwin" and CHARS:
        return s[:80]
    return s.encode("utf-8")[:80].decode("utf-8", "ignore")


def ledger(task, project, level, event, outcome):
    now = datetime.datetime.now()
    with open(os.path.join(ROOT, "ledger.md"), "a", encoding="utf-8", newline="\n") as f:
        f.write(f"| {now:%Y-%m-%d} | {now:%H:%M} | {task} | {project} | {level} | - | {event} | {outcome} |\n")


def transcript(session_id):
    hits = sorted(glob.glob(os.path.join(glob.escape(os.path.expanduser("~")), ".claude", "projects", "*",
                                         glob.escape(session_id) + ".jsonl")))
    return hits[0] if hits else ""


def due_label(name, sid, task):
    """The label of a retry whose worker died, from its slot file."""
    text = read(os.path.join(ROOT, ".unigent", "autoresume", f"{name}.{sid}.due"))
    f = text.split("\n", 1)[0].split(None, 4)
    return f[4].strip() if "\n" in text and len(f) == 5 and f[:2] == [task, sid] else ""


def refresh(agents, answered, pending):
    for rec in records():
        name, path, status, sid, task, level = (rec[c] for c in ("Project", "Path", "Status", "Session", "Task ID", "Level"))
        if sid == "-":
            continue
        entry = next((s for s in agents if s.get("id") == sid or s.get("sessionId", "").startswith(sid)), None)
        state = str(entry.get("state", "")) if entry else ""
        new = status
        if state == "working":
            new = "working"
        elif state == "blocked":
            new = "needs-input"
        elif state == "failed":
            new = "failed"
        elif state == "stopped":
            if status in ("working", "needs-input"):
                new = "stopped"
        elif state == "":  # not listed (removed or cleaned up): a result file below still decides; else it did not finish
            if answered and status == "working":
                new = "stopped"
        elif status == "working":
            new = "idle"
        # Failed stays failed: a session that ended on an API error is listed as blocked, but it asks nothing.
        if status == "failed" and new == "needs-input":
            new = "failed"
        # A pause is on purpose: whatever the listing says (stopped, gone), it stays paused until it works again.
        if status == "paused" and new != "working":
            new = "paused"
        sync(name, sid)
        result = os.path.join(hook.task_home(path, task), "result.md")
        text = read(result)
        # An interim result the watchdog wrote is not the session's own: the status stays what it is (stopped).
        interim = bool(re.search(r"^Interim: written by the watchdog", text, re.M))
        if task != "-" and os.path.isfile(result) and not interim and new not in ("working", "paused"):
            rs = line_value(text, "Status").lower()
            if rs.startswith("done"):
                new = "idle"
            elif rs.startswith(("blocked", "needs")):
                new = "needs-input"
            summary = cut80(hook.scrub(line_value(text, "Summary")))
            if summary:
                sset(name, sid, "Last task=" + summary)
        if new == "idle" and not has_rules(path):
            new = "dormant"
        # A local bootstrap is not activated by finishing: the owner reads the file first.
        if new == "idle" and status != "idle" and task != "-":
            mark = os.path.join(hook.task_home(path, task), "local-guide")
            if os.path.isfile(mark) and "activated" not in read(mark):
                new = "dormant"
        # A session that ended without a result because its last turn failed on an API error (a hook may have
        # missed it): retried when transient, failed when not. While a retry waits, the status stays working.
        if status == "working" and new != "working":
            if f"{name}.{sid}" in pending:
                new = status
            elif task != "-" and (not os.path.isfile(result) or interim
                                  or not re.search(r"^Status:\s*(done|blocked|needs)", text, re.M | re.I)):
                retry = autoresume.enabled() and not autoresume.gave_up(task)
                # A retry whose worker died (restart, shutdown) left its slot behind: run it now.
                label = due_label(name, sid, task) if retry else ""
                if not label and state in ("done", "failed", "blocked"):
                    s = next((s for s in agents if s.get("id") == sid), None)
                    tr = transcript(s.get("sessionId", "")) if s else ""
                    if tr:
                        last, error = autoresume._last_turn(tr)
                        if error or autoresume.is_transient(last):
                            turn = autoresume.last_turn_text(tr)
                            if retry and autoresume.is_transient(turn):
                                label = autoresume.kind(turn)
                            else:
                                new = "failed"
                                ledger(task, name, level, "turn-failed", "api error, not retried")
                if label:
                    print(f"\x1eresume\t{name}\t{sid}\t{label}")
                    new = status
        if new != status:
            sset(name, sid, "Status=" + new)
            if status == "paused":
                sset(name, sid, "Paused=-")
    # A project's other sessions (every record after its first) leave the record once finished and no longer listed.
    if answered:
        listed = {s.get("id") for s in agents}
        for x in list(others()):
            if x["Status"] in ("idle", "stopped", "dormant") and x["Session"] not in listed:
                try:
                    reg.main(["reg.py", "drop", x["Project"], x["Session"]])
                except SystemExit:
                    pass


def setting(name, default):
    try:
        with open(os.path.join(ROOT, name), "rb") as f:
            return f.read().decode("utf-8", "surrogateescape").rstrip("\n")
    except OSError:
        return default


def running(live):
    """Task sessions working now, the rule of task_sessions in lib.sh."""
    skip = {x["Session"] for x in records() if x["Status"] in ("paused", "idle")}
    real_home = os.path.realpath(ROOT)
    n = 0
    for s in live:
        if s.get("kind") != "background" or s.get("state") != "working" or s.get("id") in skip:
            continue
        real = os.path.realpath(s.get("cwd") or "/")
        if not re.search(r"-L[0-3]$", s.get("name", "")) or real == real_home or real.startswith(real_home + os.sep):
            continue
        n += s.get("status") != "waiting"   # a process waiting on a prompt counts as blocked
    return n


TOOLS = {"claude": "◆ Claude Code", "agy": "↑ Antigravity"}   # mark and full name, the same as in the panel


def tool_label(value):
    """An empty or "-" value is a row from before there were tools, so Claude Code; an unknown one keeps its name."""
    value = value.strip()
    return TOOLS.get("claude" if value in ("", "-") else value, "? " + value)


def table():
    """Every project's row, the columns as wide as their longest value. A terminal too narrow for the last task
    ($COLUMNS, set by status.sh only for a terminal) gets it wrapped under its row."""
    with locked(reg.LOCK):
        rows = reg.load()[3]
    head = ["Project", "Status", "Tool", "Level", "Session", "Last task"]
    body = [[r["Project"], r["Status"], tool_label(r["Tool"]), r["Level"], r["Session"], r["Last task"]] for r in rows]
    if body:
        labels = [x[2] for x in body]
        names = list(TOOLS.values()) + sorted(set(labels) - set(TOOLS.values()))
        print("tools: " + " · ".join(f"{n} {labels.count(n)}" for n in names if n in labels))
    wide = [max(len(x[i]) for x in [head] + body) for i in range(5)]
    start = sum(wide) + 6   # where the last column begins
    try:
        cols = int(os.environ.get("COLUMNS") or 0)
    except ValueError:
        cols = 0
    for x in [head, ["-" * w for w in wide] + ["-" * len(head[5])]] + body:
        line = " " + " ".join(v.ljust(w) for v, w in zip(x, wide))
        if not cols or start + len(x[5]) <= cols:
            print(f"{line} {x[5]}".rstrip())
        elif start + 20 <= cols:
            print("\n".join(textwrap.wrap(x[5], cols, initial_indent=line + " ", subsequent_indent=" " * start,
                                          drop_whitespace=True) or [line.rstrip()]))
        else:   # not even the fixed columns fit: one short line each
            if x[0].startswith("-"):
                continue
            for text, indent in ((f"{x[0]}  {x[1]}", " "), (f"{x[2]} · {x[3]} · {x[4]}", "   "), (x[5], "   ")):
                print("\n".join(textwrap.wrap(text, max(cols, 24), initial_indent=indent, subsequent_indent=indent)))
    print()


def show(live):
    try:
        usage.main([])
    except Exception:
        pass
    print(f"usage-mode: {setting('usage-mode', 'unset')}   running: {running(live)}")
    table()
    # The table shows each project's latest session; the others it has open follow it.
    for x in others():
        tool = tool_label("agy" if os.path.isfile(os.path.join(ROOT, ".unigent", "agy", x["Session"] + ".json")) else "claude")
        print(f"also open on {x['Project']}: session {x['Session']} · {tool} · {x['Level']} · {x['Status']} (task {x['Task ID']})")
    if any(x["Tool"] == "agy" and x["Session"] != "-" for x in records()):
        print("Antigravity (agy): live messaging, needs-input signal, helpers, auto-resume, usage and push are not supported (unigent tools)")
    slots = "".join(setting("project-slots", "").split())
    if slots in ("2", "3"):
        try:
            locale.setlocale(locale.LC_COLLATE, "")   # the order a shell glob gives
        except locale.Error:
            pass
        files = glob.glob(os.path.join(glob.escape(ROOT), "projects", "*", "work-branch"))
        for name in sorted((os.path.basename(os.path.dirname(f)) for f in files if os.path.isfile(f)), key=locale.strxfrm):
            print(f"note: project-slots is {slots} but does not apply to {name} (shared working branch): one session at a time")
    queue = os.path.join(ROOT, "queue.md")
    if os.path.isfile(queue):
        print(f"queued: {sum(x.startswith('| 20') for x in read(queue).split(chr(10)))} (queue.md)")
    sys.stdout.flush()
    try:
        livechg.listing(ROOT)
    except Exception:
        pass


def main(argv):
    global CHARS
    mode, answered, CHARS, pending = argv[1], argv[2] == "1", argv[3] == "1", set(argv[4:])
    sys.stdout.reconfigure(encoding="utf-8", errors="surrogateescape", newline="\n")
    every, _, live = sys.stdin.buffer.read().decode("utf-8", "replace").partition("\0")
    if mode != "print":
        agents = listing(every) if answered else None
        refresh(agents or [], agents is not None, pending)
    if mode != "refresh":
        show(listing(live) or [])


if __name__ == "__main__":
    main(sys.argv)
