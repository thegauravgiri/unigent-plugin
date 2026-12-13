#!/usr/bin/env python3
"""List candidate projects for onboarding.

  discover.py [--json] [--all]

Scans the roots in unigent/roots (one path per line; default ~/Developer), two levels deep.
A candidate is a git repository root, or a folder with a CLAUDE.md or AGENTS.md that is not inside one.
Skips unigent itself, temp/, node_modules and projects already registered (unless --all).
Prints a numbered table sorted by last commit (newest first), with a suggested project name.
Run with `python3 -I`.
"""
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home, CODE  # noqa: E402
ROOT = home()
import reg  # noqa: E402

SKIP = {"node_modules", "temp", "tmp", ".git", "vendor", ".venv", "venv", "dist", "build"}


def roots():
    f = os.path.join(ROOT, "roots")
    if os.path.isfile(f):
        rs = [os.path.expanduser(l.strip()) for l in open(f) if l.strip() and not l.startswith("#")]
    else:
        rs = [os.path.expanduser("~/Developer")]
    return [os.path.realpath(r) for r in rs if os.path.isdir(r)]


def last_commit(p):
    try:
        return subprocess.run(["git", "-C", p, "log", "-1", "--format=%cs"], capture_output=True,
                              text=True, timeout=5).stdout.strip() or "-"
    except Exception:
        return "-"


def scan():
    uni = os.path.realpath(ROOT)
    code = os.path.realpath(CODE)
    found = []
    for r in roots():
        for name in sorted(os.listdir(r)):
            p1 = os.path.join(r, name)
            if name.startswith(".") or name in SKIP or not os.path.isdir(p1) or os.path.realpath(p1) in (uni, code) or os.path.isfile(os.path.join(p1, ".claude-plugin", "plugin.json")):
                continue
            git1 = os.path.isdir(os.path.join(p1, ".git"))
            rules1 = any(os.path.isfile(os.path.join(p1, f)) for f in ("CLAUDE.md", "AGENTS.md"))
            if git1 or rules1:
                found.append(p1)
                if git1:
                    continue  # don't descend into a repo
            for sub in sorted(os.listdir(p1)):
                p2 = os.path.join(p1, sub)
                if sub.startswith(".") or sub in SKIP or not os.path.isdir(p2):
                    continue
                if os.path.isdir(os.path.join(p2, ".git")) or any(
                        os.path.isfile(os.path.join(p2, f)) for f in ("CLAUDE.md", "AGENTS.md")):
                    found.append(p2)
    # A folder that is not a repo but holds repos is a workspace: list its repos instead (named <folder>-<repo>).
    out = []
    for p in found:
        if os.path.isdir(os.path.join(p, ".git")):
            out.append(p)
            continue
        kids = [os.path.join(p, k) for k in sorted(os.listdir(p))
                if not k.startswith(".") and os.path.isdir(os.path.join(p, k, ".git"))]
        out += kids if kids else [p]
    return out


def trusted(p, git):
    try:
        proj = json.load(open(os.path.expanduser("~/.claude.json"))).get("projects", {})
    except Exception:
        return False
    ok = lambda x: proj.get(x, {}).get("hasTrustDialogAccepted") is True
    if git:
        return ok(p)
    while True:
        if ok(p):
            return True
        n = os.path.dirname(p)
        if n == p:
            return False
        p = n


def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def main():
    as_json, include_all = "--json" in sys.argv, "--all" in sys.argv
    _, _, _, rows = reg.load()
    registered = {os.path.realpath(r["Path"]): r["Project"] for r in rows}
    paths = scan()
    base_count = {}
    for p in paths:
        base_count[slug(os.path.basename(p))] = base_count.get(slug(os.path.basename(p)), 0) + 1
    out = []
    for p in paths:
        rp = os.path.realpath(p)
        if rp in registered and not include_all:
            continue
        b = slug(os.path.basename(p))
        top = os.path.realpath(os.path.dirname(p)) in roots()
        parent = os.path.dirname(p)
        in_workspace = not top and os.path.isfile(os.path.join(parent, "CLAUDE.md")) and not os.path.isdir(os.path.join(parent, ".git"))
        name = (slug(os.path.basename(parent)) + "-" + b) if in_workspace else (
            b if base_count[b] == 1 or top else slug(os.path.basename(parent)) + "-" + b)
        out.append({
            "name": name, "path": rp, "last": last_commit(p),
            "git": os.path.isdir(os.path.join(p, ".git")),
            "rules": any(os.path.isfile(os.path.join(d, f)) for d in (p, os.path.dirname(p))
                         for f in ("CLAUDE.md", "AGENTS.md")) if not os.path.isdir(os.path.join(os.path.dirname(p), ".git")) else
                     any(os.path.isfile(os.path.join(p, f)) for f in ("CLAUDE.md", "AGENTS.md")),
            "parent": os.path.basename(os.path.dirname(p)),
            "registered": registered.get(rp, ""),
            "trusted": trusted(rp, os.path.isdir(os.path.join(p, ".git"))),
        })
    out.sort(key=lambda x: x["last"], reverse=True)
    for i, x in enumerate(out, 1):
        x["n"] = i
    if as_json:
        print(json.dumps(out, indent=1))
        return
    print(f"{'#':>3}  {'last':10}  git  rules  trust  {'name':34}  path")
    for x in out:
        print(f"{x['n']:>3}  {x['last']:10}  {'yes' if x['git'] else ' - ':3}  {'yes' if x['rules'] else ' - ':5}  {'yes' if x['trusted'] else ' - ':5}  "
              f"{x['name'][:34]:34}  {x['path'].replace(os.path.expanduser('~'), '~')}"
              + (f"  (registered as {x['registered']})" if x["registered"] else ""))


if __name__ == "__main__":
    main()
