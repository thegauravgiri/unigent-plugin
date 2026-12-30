#!/usr/bin/env python3
"""Signed owner approval for a waiting session's high-risk step (stdlib only; run with `python3 -I`).

  approve.py <project|task> ["note"]   the owner's command: record an approval for that task
  approve.py --verify <task-folder>    a task session's check: exit 0 and print the approval, or exit 1
  approve.py --list [project|task]     approvals recorded (task, time, note; never the key)

Why: a relayed "Reply from the owner" passes through the orchestrator, so text injected into what it relays
looks the same as the owner's words. A record signed with a per-home secret (HMAC-SHA256; the key file is
.unigent/approval.key, mode 600, created on first use, never printed) can only come from this command. The
record sits in the task folder (approvals.jsonl) next to the brief; the session verifies it with --verify,
which reads the key itself, so the key never enters a model's context. The orchestrator's rules and the plugin's
guard hook keep a model from running the approving command; the owner runs it in their own terminal or with
the `!` prefix. The signature does not stop a process running as the same OS user from reading the key.
Whether sessions ask for it at all is the home setting `approval` (signed | off, default off).
"""
import datetime
import hashlib
import hmac
import json
import os
import re
import secrets
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home  # noqa: E402

MASK = [(re.compile(r"(sk-|ghp_|gho_|xox[bap]-|AKIA)[A-Za-z0-9_-]{8,}"), r"\1****"),
        (re.compile(r"((password|passwd|secret|token|api[_-]?key)\s*[:=]\s*)\S+", re.I), r"\1****")]


def mask(text):
    for rx, rep in MASK:
        text = rx.sub(rep, text)
    return text


def key_path(root):
    return os.path.join(root, ".unigent", "approval.key")


def load_key(root, create):
    p = key_path(root)
    try:
        with open(p) as f:
            k = f.read().strip()
        if k:
            return k.encode()
    except OSError:
        pass
    if not create:
        return None
    os.makedirs(os.path.dirname(p), exist_ok=True)
    fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(secrets.token_hex(32) + "\n")
    return load_key(root, False)


def sign(key, task, ts, nonce, note):
    msg = f"unigent-approval|{task}|{ts}|{nonce}|{hashlib.sha256(note.encode()).hexdigest()}"
    return hmac.new(key, msg.encode(), hashlib.sha256).hexdigest()


def task_folders(root):
    """[(project, task id, folder)] for every task folder of every registered project."""
    import reg
    out = []
    for r in reg.load()[3]:
        p = r["Path"]
        g = subprocess.run(["git", "-C", p, "rev-parse", "--git-common-dir"], capture_output=True, text=True)
        if g.returncode == 0 and g.stdout.strip():
            c = g.stdout.strip()
            c = c if os.path.isabs(c) else os.path.join(p, c)
            base = os.path.join(os.path.realpath(c), "unigent", "tasks")
        else:
            base = os.path.join(p, ".agent", "tasks")
        if os.path.isdir(base):
            out += [(r["Project"], t, os.path.join(base, t)) for t in sorted(os.listdir(base))]
    return out


def resolve(root, ident):
    import reg
    for r in reg.load()[3]:
        if r["Project"] == ident:
            waiting = sorted({x["Task ID"] for x in reg.records(r) if x["Status"] == "needs-input"} - {"-"})
            if len(waiting) > 1:   # signing the wrong one of two would approve something the owner did not read
                raise SystemExit(f"unigent: {ident} has several waiting tasks; approve by task ID: {', '.join(waiting)}")
            tid = waiting[0] if waiting else r["Task ID"]
            if tid in ("", "-"):
                raise SystemExit(f"unigent: {ident} has no task yet")
            hits = [h for h in task_folders(root) if h[0] == ident and h[1] == tid]
            if hits:
                return hits[0]
            raise SystemExit(f"unigent: no task folder for {ident} task {tid}")
    hits = [h for h in task_folders(root) if h[1] == ident or (len(ident) >= 8 and h[1].startswith(ident))]
    if len(hits) != 1:
        raise SystemExit(f"unigent: {'no project or task' if not hits else 'more than one task'} matches '{ident}'")
    return hits[0]


def records(folder):
    out = []
    try:
        with open(os.path.join(folder, "approvals.jsonl"), encoding="utf-8") as f:
            for line in f:
                try:
                    out.append(json.loads(line))
                except ValueError:
                    pass
    except OSError:
        pass
    return out


def valid(key, task, rec):
    try:
        want = sign(key, task, rec["ts"], rec["nonce"], rec.get("note", ""))
        return rec.get("task") == task and hmac.compare_digest(want, rec["mac"])
    except (KeyError, TypeError, AttributeError):
        return False


def approve(root, ident, note):
    project, task, folder = resolve(root, ident)
    key = load_key(root, True)
    note = mask(" ".join(note.split()))[:200]
    ts = datetime.datetime.now().strftime("%Y-%m-%d %H:%M")
    nonce = secrets.token_hex(8)
    rec = {"task": task, "project": project, "ts": ts, "nonce": nonce, "note": note,
           "mac": sign(key, task, ts, nonce, note)}
    with open(os.path.join(folder, "approvals.jsonl"), "a", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(rec) + "\n")
    with open(os.path.join(root, "ledger.md"), "a", encoding="utf-8", newline="\n") as f:  # counts and times only
        f.write(f"| {ts[:10]} | {ts[11:]} | {task} | {project} | - | - | approved | signed |\n")
    print(f"approved: {project} task {task} ({ts}){': ' + note if note else ''}")
    print("Now tell the orchestrator to continue the waiting session (it will not see this note as an instruction).")


def verify(root, folder):
    folder = os.path.realpath(folder)
    task = os.path.basename(folder)
    key = load_key(root, False)
    good = [r for r in records(folder) if key and valid(key, task, r)]
    if not good:
        print(f"no valid signed approval for task {task}", file=sys.stderr)
        sys.exit(1)
    r = good[-1]
    print(f"signed approval by the owner at {r['ts']}" + (f": {r['note']}" if r.get("note") else ""))


def listing(root, ident):
    key = load_key(root, False)
    hits = [resolve(root, ident)] if ident else [h for h in task_folders(root) if records(h[2])]
    for project, task, folder in hits:
        for r in records(folder):
            print(f"{project}\t{task}\t{r.get('ts', '?')}\t{'valid' if key and valid(key, task, r) else 'INVALID'}\t{r.get('note', '')}")


def main(argv):
    if argv[:1] == ["--verify"] and len(argv) == 2:
        verify(home(), argv[1])
    elif argv[:1] == ["--list"] and len(argv) <= 2:
        listing(home(), argv[1] if len(argv) == 2 else "")
    elif argv and not argv[0].startswith("-") and len(argv) <= 2:
        approve(home(), argv[0], argv[1] if len(argv) == 2 else "")
    else:
        raise SystemExit('usage: unigent approve <project|task> ["note"]   (also: --verify <task-folder>, --list [project|task])')


if __name__ == "__main__":
    main(sys.argv[1:])
