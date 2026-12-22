#!/usr/bin/env python3
"""Registry helper for unigent (registry.md is a Markdown table).

  reg.py get <project> [Column]       print one column (default: the whole row as Column=value lines)
  reg.py set <project> Column=value…  update columns; Updated is set to today automatically
                                      (a single-word column also takes the pair form: set <project> Base dev)
  reg.py add <project> <path> [group] [tool] [status]
  reg.py rm <project>                 remove a project's row (offboarding; files are untouched)
  reg.py match <cwd>                  print the project whose Path contains cwd (longest match); exit 1 if none
  reg.py list                         Project<TAB>Path<TAB>Status<TAB>Session<TAB>Task ID<TAB>Group per row

Work (the project's shared working branch) is read and set like a column but kept in
projects/<project>/work-branch, not in the table: an older unigent (the published copy after `dev-mode off`)
rewrites the table with its own columns and would drop it.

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


def work_file(name):
    return os.path.join(ROOT, "projects", name, "work-branch")


def work_get(name):
    try:
        with open(work_file(name), encoding="utf-8") as f:
            return f.read().strip() or "-"
    except OSError:
        return "-"


def work_check(row, v):
    if v in ("", "-"):
        return
    base = row.get("Base", "-")
    if not re.fullmatch(r"[A-Za-z0-9._][A-Za-z0-9._/-]*", v) or v in ("main", "master", "HEAD") or v == base:
        die(f"bad shared working branch for Work: {v} (a branch name, not main, master or the Base branch; '-' turns it off)")


def work_set(name, v):
    p = work_file(name)
    if v in ("", "-"):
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
                print(work_get(args[0]) if args[1] == "Work" else r.get(args[1], "-"))
            else:
                for c in COLS:
                    print(f"{c}={r[c]}")
                print(f"Work={work_get(args[0])}")
        elif cmd == "set":
            r = find(rows, args[0]) or die(f"unknown project: {args[0]}")
            rest, pairs = args[1:], []
            while rest:
                if "=" not in rest[0] and rest[0] in COLS + ["Work"] and len(rest) > 1:   # `Base dev`
                    pairs.append((rest[0], rest[1])); rest = rest[2:]
                else:
                    k, _, v = rest[0].partition("="); pairs.append((k, v)); rest = rest[1:]
            work = None
            for k, v in pairs:
                if k == "Work":
                    work = v
                    continue
                if k not in COLS or k in ("Project",):
                    die(f"bad column: {k}")
                if k == "Base" and v not in ("", "-") and not re.fullmatch(r"[A-Za-z0-9._/][A-Za-z0-9._/-]*", v):
                    die(f"bad branch name for Base: {v}")
                if k == "Status" and v not in STATUSES:
                    die(f"bad status: {v} (use {', '.join(sorted(STATUSES))})")
                r[k] = clean(v)
            if work is not None:   # checked after the other pairs, so a new Base counts
                work_check(r, work)
            r["Updated"] = datetime.date.today().isoformat()
            if work is not None:
                work_set(args[0], work)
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
            work_set(args[0], "-")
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
        elif cmd == "list":
            for r in rows:
                print("\t".join(r[c] for c in ("Project", "Path", "Status", "Session", "Task ID", "Group")))
        else:
            die(__doc__)


if __name__ == "__main__":
    main(sys.argv)
