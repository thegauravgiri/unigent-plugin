#!/usr/bin/env python3
"""Registry helper for unigent (registry.md is a Markdown table).

  reg.py get <project> [Column]       print one column (default: the whole row as Column=value lines)
  reg.py set <project> Column=value…  update columns; Updated is set to today automatically
                                      (a single-word column also takes the pair form: set <project> Base dev)
  reg.py add <project> <path> [group] [tool] [status]
  reg.py rm <project>                 remove a project's row (offboarding; files are untouched)
  reg.py match <cwd>                  print the project whose Path contains cwd (longest match); exit 1 if none
  reg.py list                         Project<TAB>Path<TAB>Status<TAB>Session<TAB>Task ID<TAB>Group per row

A project can have more than one open task session (home setting `project-slots`). The row holds the latest
dispatched one, so `get` answers as before; the others are kept in projects/<project>/sessions, one per line:
session, task ID, level, status, paused (tab-separated).

  reg.py records [project]            like list, plus Level and Paused: one line per session, the row's first
  reg.py sessions <project>           Session<TAB>Task ID<TAB>Level<TAB>Status<TAB>Paused per open session
  reg.py sget <project> <sel> <Column>     that session's value; sel is a session ID, task ID or session name
  reg.py sset <project> <sel> Column=value…  update that session (Session, Status, Level, Paused, Last task)
  reg.py park <project>               keep the row's session as another open one, before the row is reused
  reg.py drop <project> <sel>         forget one of the other sessions

Work (the project's shared working branch) is read and set like a column but kept in
projects/<project>/work-branch, not in the table: an older unigent (the published copy after `dev-mode off`)
rewrites the table with its own columns and would drop it.

Records (`local` or `commit`, default commit) says whether task records go into the project's git history; kept in
projects/<project>/records for the same reason.

Run with `python3 -I`. Writes are locked and atomic, so hooks and scripts can call it concurrently.
"""
import datetime
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home, locked  # noqa: E402
ROOT = home()
REG = os.path.join(ROOT, "registry.md")
LOCK = os.path.join(ROOT, ".registry.lock")
COLS = ["Project", "Path", "Status", "Session", "Last task", "Updated", "Task ID", "Level", "Group", "Tool", "Paused", "Base"]
STATUSES = {"dormant", "idle", "working", "needs-input", "failed", "stopped", "queued", "paused"}


def clean(v):
    v = " ".join(str(v).split()).replace("|", "/")
    return v if v else "-"


def load():
    lines = open(REG, encoding="utf-8").read().split("\n")
    hi = next(i for i, l in enumerate(lines) if l.startswith("| Project |"))
    rows, end = [], hi + 2
    for j in range(hi + 2, len(lines)):
        l = lines[j]
        if not l.startswith("|"):
            break
        cells = [c.strip() for c in l.strip().strip("|").split("|")]
        cells += ["-"] * (len(COLS) - len(cells))
        rows.append(dict(zip(COLS, cells)))
        end = j + 1
    return lines, hi, end, rows


def save(lines, hi, end, rows):
    out = ["| " + " | ".join(COLS) + " |", "| " + " | ".join("---" for _ in COLS) + " |"]
    out += ["| " + " | ".join(clean(r.get(c, "-")) for c in COLS) + " |" for r in rows]
    text = "\n".join(lines[:hi] + out + lines[end:])
    tmp = REG + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, REG)


REC = ["Session", "Task ID", "Level", "Status", "Paused"]


def sessions_file(name):
    return os.path.join(ROOT, "projects", name, "sessions")


def extras(row):
    """The project's other open sessions. One the row already names is not another."""
    out = []
    try:
        with open(sessions_file(row["Project"]), encoding="utf-8") as f:
            for line in f:
                c = [x.strip() for x in line.rstrip("\n").split("\t")]
                c += ["-"] * (len(REC) - len(c))
                if c[0] not in ("-", "", row["Session"]):
                    out.append(dict(zip(REC, c)))
    except OSError:
        pass
    return out


def save_extras(name, recs):
    p = sessions_file(name)
    if not recs:
        if os.path.isfile(p):
            os.remove(p)
        return
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p + ".tmp", "w", encoding="utf-8", newline="\n") as f:
        for r in recs:
            f.write("\t".join(clean(r.get(c, "-")) for c in REC) + "\n")
    os.replace(p + ".tmp", p)


def records(row):
    """The row (as it is, session or not) and then the other open sessions, each with all of the row's columns."""
    return [row] + [dict(row, **e) for e in extras(row)]


def pick(row, sel):
    """The record a session ID, task ID or session name (<project>-<task>-L<n>) stands for, or None."""
    if sel in ("-", ""):
        return None
    name = re.match(re.escape(row["Project"]) + r"-(\d{8}-\d{4}-.+)-L[0-3]$", sel)
    recs = [r for r in records(row) if r["Session"] != "-"]
    for key, want in (("Session", sel), ("Task ID", sel), ("Task ID", name.group(1) if name else None)):
        hit = next((r for r in recs if r[key] == want), None)
        if hit:
            return hit
    return None


def view(row, session):
    """The row as that session sees it: its own task, level and status. The row itself when unknown."""
    return pick(row, session) or row


def update(lines, hi, end, rows, row, sel, pairs):
    """Write columns to the record `sel` stands for. False when there is none."""
    rec = pick(row, sel)
    if not rec:
        return False
    if rec["Session"] == row["Session"]:
        for k, v in pairs:
            row[k] = clean(v)
        row["Updated"] = datetime.date.today().isoformat()
        save(lines, hi, end, rows)
    else:
        recs = extras(row)
        for e in recs:
            if e["Session"] == rec["Session"]:
                e.update({k: clean(v) for k, v in pairs if k in REC})
        save_extras(row["Project"], recs)
    return True


# Settings kept beside the table: column name -> (file in projects/<name>/, value when the file is absent)
SIDE = {"Work": ("work-branch", "-"), "Records": ("records", "commit"), "Preview": ("preview", "-")}


def side_file(name, col):
    return os.path.join(ROOT, "projects", name, SIDE[col][0])


def side_get(name, col):
    try:
        with open(side_file(name, col), encoding="utf-8") as f:
            return f.read().strip() or SIDE[col][1]
    except OSError:
        return SIDE[col][1]


def work_check(row, v):
    if v in ("", "-"):
        return
    base = row.get("Base", "-")
    if not re.fullmatch(r"[A-Za-z0-9._][A-Za-z0-9._/-]*", v) or v in ("main", "master", "HEAD") or v == base:
        die(f"bad shared working branch for Work: {v} (a branch name, not main, master or the Base branch; '-' turns it off)")


def side_set(name, col, v):
    p = side_file(name, col)
    if v in ("", "-", SIDE[col][1]):
        if os.path.isfile(p):
            os.remove(p)
        return
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        f.write(v + "\n")


def find(rows, name):
    for r in rows:
        if r["Project"] == name:
            return r
    return None


def die(msg, code=1):
    print(msg, file=sys.stderr)
    sys.exit(code)


def main(argv):
    if len(argv) < 2:
        die(__doc__)
    cmd, args = argv[1], argv[2:]
    with locked(LOCK):
        lines, hi, end, rows = load()
        if cmd == "get":
            r = find(rows, args[0]) or die(f"unknown project: {args[0]}")
            if len(args) > 1:
                print(side_get(args[0], args[1]) if args[1] in SIDE else r.get(args[1], "-"))
            else:
                for c in COLS:
                    print(f"{c}={r[c]}")
                for c in SIDE:
                    print(f"{c}={side_get(args[0], c)}")
        elif cmd == "set":
            r = find(rows, args[0]) or die(f"unknown project: {args[0]}")
            rest, pairs = args[1:], []
            while rest:
                if "=" not in rest[0] and rest[0] in COLS + list(SIDE) and len(rest) > 1:   # `Base dev`
                    pairs.append((rest[0], rest[1])); rest = rest[2:]
                else:
                    k, _, v = rest[0].partition("="); pairs.append((k, v)); rest = rest[1:]
            side = {}
            for k, v in pairs:
                if k in SIDE:
                    side[k] = v
                    continue
                if k not in COLS or k in ("Project",):
                    die(f"bad column: {k}")
                if k == "Base" and v not in ("", "-") and not re.fullmatch(r"[A-Za-z0-9._/][A-Za-z0-9._/-]*", v):
                    die(f"bad branch name for Base: {v}")
                if k == "Status" and v not in STATUSES:
                    die(f"bad status: {v} (use {', '.join(sorted(STATUSES))})")
                r[k] = clean(v)
            if "Work" in side:   # checked after the other pairs, so a new Base counts
                work_check(r, side["Work"])
            if side.get("Records", "-") not in ("", "-", "local", "commit"):
                die(f"bad value for Records: {side['Records']} (use local or commit)")
            if side.get("Preview", "-") not in ("", "-") and not re.fullmatch(r"https?://\S+", side["Preview"]):
                die(f"bad value for Preview: {side['Preview']} (an http(s) URL, which may hold {{pr}} or {{branch}})")
            r["Updated"] = datetime.date.today().isoformat()
            for c, v in side.items():
                side_set(args[0], c, v)
            save(lines, hi, end, rows)
        elif cmd == "add":
            name, path = args[0], os.path.realpath(os.path.expanduser(args[1]))
            if find(rows, name):
                die(f"project already registered: {name}")
            if any(os.path.realpath(r["Path"]) == path for r in rows):
                die(f"path already registered: {path}")
            status = args[4] if len(args) > 4 and args[4] else "idle"
            if status not in STATUSES:
                die(f"bad status: {status}")
            rows.append({"Project": name, "Path": path, "Status": status, "Session": "-", "Last task": "-",
                         "Updated": datetime.date.today().isoformat(), "Task ID": "-", "Level": "-",
                         "Group": args[2] if len(args) > 2 and args[2] else "-",
                         "Tool": args[3] if len(args) > 3 and args[3] else "claude"})
            save(lines, hi, end, rows)
        elif cmd == "rm":
            r = find(rows, args[0]) or die(f"unknown project: {args[0]}")
            rows.remove(r)
            for c in SIDE:
                side_set(args[0], c, "-")
            save_extras(args[0], [])
            save(lines, hi, end, rows)
        elif cmd == "match":
            cwd = os.path.realpath(args[0])
            best = None
            for r in rows:
                p = os.path.realpath(r["Path"])
                if (cwd == p or cwd.startswith(p + os.sep)) and (best is None or len(p) > len(best[1])):
                    best = (r["Project"], p)
            if not best:
                sys.exit(1)
            print(best[0])
        elif cmd == "records":
            for r in rows:
                if not args or r["Project"] == args[0]:
                    for x in records(r):
                        print("\t".join(x[c] for c in ("Project", "Path", "Status", "Session", "Task ID", "Group", "Level", "Paused")))
        elif cmd in ("sessions", "sget", "sset", "park", "drop"):
            r = find(rows, args[0]) or die(f"unknown project: {args[0]}")
            if cmd == "sessions":
                for x in records(r):
                    if x["Session"] != "-":
                        print("\t".join(x[c] for c in REC))
            elif cmd == "sget":
                x = pick(r, args[1]) or sys.exit(1)
                print(x.get(args[2], "-"))
            elif cmd == "sset":
                pairs = [(k, v) for k, _, v in (a.partition("=") for a in args[2:])]
                for k, v in pairs:
                    if k not in REC + ["Last task"] or k == "Task ID":
                        die(f"bad column: {k}")
                    if k == "Status" and v not in STATUSES:
                        die(f"bad status: {v} (use {', '.join(sorted(STATUSES))})")
                if not update(lines, hi, end, rows, r, args[1], pairs):
                    sys.exit(1)
            elif cmd == "park":
                if r["Session"] != "-":
                    save_extras(args[0], extras(r) + [{c: r[c] for c in REC}])
            else:
                x = pick(r, args[1])
                save_extras(args[0], [e for e in extras(r) if not x or e["Session"] != x["Session"]])
        elif cmd == "list":
            for r in rows:
                print("\t".join(r[c] for c in ("Project", "Path", "Status", "Session", "Task ID", "Group")))
        else:
            die(__doc__)


if __name__ == "__main__":
    main(sys.argv)
