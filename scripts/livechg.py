#!/usr/bin/env python3
"""Merged tasks: the after-merge hook point and the live-change follow-up (stdlib only).

  livechg.py scan                 notice task branches that are now merged: write merged.txt in the task folder,
                                  a ledger row "merged", and run the owner's hooks/after-merge once
  livechg.py list                 merged live changes the owner has not confirmed, with the host's build run
  livechg.py confirm <task> [note]  the owner confirms a live change works on the live system
  livechg.py build <kind> <json> <sha>   (helper, used by tests) one line: build state for a commit

A task is a live change when its brief says `Live change: yes`. After its branch is merged, it stays "merged, not
confirmed" until `unigent confirm <task>`. How to check the app itself comes from the task's handoff.md, never
from the plugin. A rebase merge counts (`git cherry` finds every commit on the base); a squash merge of several commits is not
seen as merged (same limit as cleanup), and confirm still works.
The hook receives: task id, project, branch, pull request id (or -), result.md path. It runs from the project
folder with a 60 second limit; its failure only goes to the ledger. Run with `python3 -I`.
"""
import datetime
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "hooks"))
from paths import home  # noqa: E402
import limit  # noqa: E402

HOOK_TIMEOUT = 60
CLI_TIMEOUT = float(os.environ.get("UNIGENT_BUILD_TIMEOUT") or 4)   # the lookups run side by side, so this is the total


def git(path, *args):
    r = subprocess.run(["git", "-C", path] + list(args), capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def projects(root):
    """[(name, path, base)] of registered git projects."""
    import reg
    out = []
    for r in reg.load()[3]:
        if git(r["Path"], "rev-parse", "--is-inside-work-tree") == "true":
            out.append((r["Project"], r["Path"], r["Base"]))
    return out


def tasks_dir(path):
    common = git(path, "rev-parse", "--git-common-dir")
    if not common:
        return ""
    if not os.path.isabs(common):
        common = os.path.join(path, common)
    return os.path.join(os.path.realpath(common), "unigent", "tasks")


def base_ref(path, base):
    """What merged is measured against: origin/<base>, else local <base> (same rule as lib.sh base_ref)."""
    if not base or base == "-":
        base = ""
        head = git(path, "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD") or ""
        for c in (head.replace("origin/", "", 1), "main", "master"):
            if c and git(path, "show-ref", "--verify", "--quiet", "refs/heads/" + c) is not None:
                base = c
                break
    if not base:
        return ""
    for ref, full in (("origin/" + base, "refs/remotes/origin/" + base), (base, "refs/heads/" + base)):
        if subprocess.run(["git", "-C", path, "show-ref", "--verify", "--quiet", full]).returncode == 0:
            return ref
    return ""


def field(path, name):
    try:
        text = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        return ""
    m = re.search(r"^[ \t>*_-]*" + re.escape(name) + r"[*_]*\s*:[*_]*\s*(.+)$", text, re.M | re.I)
    return m.group(1).strip().strip("*_`").strip() if m else ""


def is_live(task):
    return field(os.path.join(task, "brief.md"), "Live change").lower().startswith("yes")


def read1(path):
    try:
        return open(path, encoding="utf-8").readline().strip()
    except OSError:
        return ""


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text + "\n")


def ledger(root, tid, project, event, outcome):
    now = datetime.datetime.now()
    with open(os.path.join(root, "ledger.md"), "a", encoding="utf-8", newline="\n") as f:
        f.write(f"| {now:%Y-%m-%d} | {now:%H:%M} | {tid} | {project} | - | - | {event} | {outcome} |\n")


def merge_commit(path, tip, ref):
    """The commit on the base that brought the branch in: the first merge on the way, else the tip (fast-forward)."""
    out = git(path, "log", "--merges", "--ancestry-path", "--reverse", "--format=%H", f"{tip}..{ref}")
    first = (out or "").split("\n")[0].strip()
    return first or tip


def run_hook(root, path, tid, project, branch, task):
    hook = os.path.join(root, "hooks", "after-merge")
    if not (os.path.isfile(hook) and os.access(hook, os.X_OK)):
        return None
    pr = read1(os.path.join(task, "pr.txt")).split()
    args = [hook, tid, project, branch, pr[0] if pr else "-", os.path.join(task, "result.md")]
    env = dict(os.environ, UNIGENT_TASK=tid, UNIGENT_PROJECT=project, UNIGENT_BRANCH=branch,
               UNIGENT_PR=args[3], UNIGENT_RESULT=args[4], UNIGENT_HOME=root)
    try:
        r = subprocess.run(args, cwd=path, env=env, capture_output=True, text=True, timeout=HOOK_TIMEOUT)
        ok, out = r.returncode == 0, (r.stdout + r.stderr)
    except (OSError, subprocess.TimeoutExpired) as e:
        ok, out = False, f"{type(e).__name__}: {e}"
    os.makedirs(os.path.join(root, "history"), exist_ok=True)
    with open(os.path.join(root, "history", "after-merge.log"), "a", encoding="utf-8", newline="\n") as f:
        f.write(f"{datetime.datetime.now():%F %T} {tid} {project} {'ok' if ok else 'failed'}\n{out[-2000:]}\n")
    return ok


def untouched(path, common, branch, ref):
    """True when the reflog shows only the branch's creation (renames, and fast-forwards from the base, add no
    work of its own). Such a branch is an ancestor of the base without ever having been merged."""
    try:
        with open(os.path.join(common, "logs", "refs", "heads", *branch.split("/")), encoding="utf-8",
                  errors="replace") as f:
            lines = f.read().splitlines()
    except OSError:
        return False
    base = ref[len("origin/"):] if ref.startswith("origin/") else ref
    pulled = re.compile(r"^(merge|pull)\b.*(origin[ /]|\b)" + re.escape(base) + r"\b.*: Fast-forward$")
    for line in lines:
        head, _, message = line.partition("\t")
        old, new = (head.split(" ") + ["", ""])[:2]
        if not (set(old) == {"0"} or old == new or pulled.match(message)):
            return False
    return bool(lines)


def rebased(path, tip, ref):
    """Every commit of the branch is on the base under another hash. Merge commits are invisible to `git cherry`,
    so a branch that has any is not judged: its conflict resolutions could be lost."""
    out = git(path, "cherry", ref, tip)
    if not out or any(line.startswith("+") for line in out.split("\n")):
        return False
    if git(path, "rev-list", "--merges", "--count", f"{ref}..{tip}") != "0":
        return False
    # patch ids ignore whitespace and reverts, so merging must also leave the base exactly as it is (git 2.38+)
    tree = git(path, "merge-tree", "--write-tree", ref, tip)
    return tree is not None and tree == git(path, "rev-parse", ref + "^{tree}")


def refs(path, *extra):
    out = git(path, "for-each-ref", "--format=%(refname:short) %(objectname)", *extra, "refs/heads") or ""
    return dict(line.rsplit(" ", 1) for line in out.split("\n") if line)


def scan(root):
    for name, path, base in projects(root):
        td, ref = tasks_dir(path), base_ref(path, base)
        if not td or not ref or not os.path.isdir(td):
            continue
        common = os.path.dirname(os.path.dirname(td))
        tips, merged = refs(path), refs(path, "--merged", ref)   # one call each, not two per task
        for tid in sorted(os.listdir(td)):
            task = os.path.join(td, tid)
            branch = read1(os.path.join(task, "branch.txt"))
            tip = tips.get(branch)
            if not tip:
                continue
            start = read1(os.path.join(task, "start.txt"))   # written by dispatch
            marker = os.path.join(task, "merged.txt")
            if os.path.exists(marker):
                # an earlier version marked branches that never got a commit: take that back, so a real merge is seen
                if (start in ("", tip) and not os.path.exists(os.path.join(task, "confirmed.txt"))
                        and untouched(path, common, branch, ref)):
                    os.remove(marker)
                    ledger(root, tid, name, "unmerged", "no commits")
                continue
            # only finished work counts
            if not field(os.path.join(task, "result.md"), "Status").lower().startswith("done"):
                continue
            if tip == start or untouched(path, common, branch, ref):
                continue
            if branch in merged:
                sha = merge_commit(path, tip, ref)
            elif rebased(path, tip, ref):
                # the copy on the base carries the same subject; the base's head will do when it cannot be found
                subject = git(path, "log", "-1", "--format=%s", tip) or ""
                sha = (git(path, "log", "-1", "--format=%H", "--fixed-strings", f"--grep={subject}", f"{tip}..{ref}")
                       or git(path, "rev-parse", ref))
            else:
                continue
            # marker first, so a failing hook cannot make the hook run again on every status
            # Created exclusively: status and cleanup may scan at the same time, and only one may run the hook.
            try:
                with open(os.path.join(task, "merged.txt"), "x", encoding="utf-8", newline="\n") as f:
                    f.write(f"{sha} {datetime.date.today()} {ref}\n")
            except FileExistsError:
                continue
            ledger(root, tid, name, "merged", sha[:8])
            res = run_hook(root, path, tid, name, branch, task)
            if res is not None:
                ledger(root, tid, name, "after-merge", "ok" if res else "failed")
            print(f"{name}: task {tid} merged ({sha[:8]})" + ("" if res is None else f", after-merge hook {'ok' if res else 'failed'}"))


def build_state(kind, text, sha):
    """One word-ish line for a commit's build runs from a host's JSON; 'unknown' when it cannot tell."""
    try:
        data = json.loads(text)
    except ValueError:
        return "unknown"
    if kind == "github":      # gh run list --json status,conclusion,workflowName
        runs = [(r.get("workflowName", "run"), r.get("status", ""), r.get("conclusion", "")) for r in data]
    elif kind == "azure":     # az pipelines runs list -o json, filtered to the commit here
        runs = [((r.get("definition") or {}).get("name", "run"), r.get("status", ""), r.get("result", ""))
                for r in data if str(r.get("sourceVersion", "")).startswith(sha[:7]) and sha.startswith(str(r.get("sourceVersion", ""))[:7])]
    elif kind == "gitlab":    # pipelines API
        runs = [(f"pipeline {r.get('id', '')}".strip(), r.get("status", ""), r.get("status", ""))
                for r in data if r.get("sha", sha) == sha]
    else:
        return "unknown"
    if not runs:
        return "no run found"
    parts = []
    for n, status, concl in runs[:3]:
        s, c = status.lower(), concl.lower()
        if s in ("completed", "success", "failed", "canceled", "skipped"):
            word = {"success": "passed", "succeeded": "passed", "failure": "FAILED", "failed": "FAILED"}.get(c or s, c or s)
        else:
            word = "running" if s in ("in_progress", "queued", "running", "pending", "inprogress", "notstarted", "created") else (s or "unknown")
        parts.append(f"{n}: {word}")
    return "; ".join(parts)


def host_kind(path):
    import pr
    r = git(path, "remote", "get-url", "origin")
    return pr.host_info(r, "x", "y")["kind"] if r else "unknown"


def cli(path, args):
    """(stdout or None, timed out)."""
    try:
        code, out = limit.run(args, CLI_TIMEOUT, cwd=path, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, text=True,
                              env=dict(os.environ, GIT_TERMINAL_PROMPT="0", GH_PROMPT_DISABLED="1"))
    except OSError:
        return None, False
    return (out if code == 0 else None), code is None


def build_for(path, sha):
    kind = host_kind(path)
    cmds = {"github": ["gh", "run", "list", "--commit", sha, "--limit", "5", "--json", "status,conclusion,workflowName"],
            "azure": ["az", "pipelines", "runs", "list", "--top", "30", "--output", "json"],
            "gitlab": ["glab", "api", f"projects/:fullpath/pipelines?sha={sha}"]}
    if kind not in cmds:
        return "unknown (no build status for this host)"
    out, slow = cli(path, cmds[kind])
    if slow:
        return f"skipped ({cmds[kind][0]} took over {CLI_TIMEOUT:g}s)"
    if out is None:
        return f"unknown ({cmds[kind][0]} not available or not signed in)"
    return build_state(kind, out, sha)


def listing(root):
    found = []
    for name, path, _ in projects(root):
        td = tasks_dir(path)
        if not td or not os.path.isdir(td):
            continue
        for tid in sorted(os.listdir(td)):
            task = os.path.join(td, tid)
            m = read1(os.path.join(task, "merged.txt")).split()
            if not m or os.path.exists(os.path.join(task, "confirmed.txt")) or not is_live(task):
                continue
            found.append((name, path, tid, task, m))
    if not found:
        return
    with ThreadPoolExecutor(max_workers=min(len(found), 16)) as pool:
        builds = list(pool.map(lambda f: build_for(f[1], f[4][0]), found))
    print("live changes: merged, not confirmed (check the app as handoff.md says, then `unigent confirm <task>`)")
    for (name, _, tid, task, m), build in zip(found, builds):
        print(f"  {name} {tid} merged {m[1] if len(m) > 1 else '?'} {m[0][:8]}  build: {build}  how to check: {task}/handoff.md")


def confirm(root, ident, note):
    hits = []
    for name, path, _ in projects(root):
        td = tasks_dir(path)
        if td and os.path.isdir(td):
            hits += [(name, os.path.join(td, t), t) for t in sorted(os.listdir(td)) if t == ident or (len(ident) >= 8 and t.startswith(ident))]
    if len(hits) != 1:
        raise SystemExit(f"unigent: {'no task' if not hits else 'more than one task'} matches '{ident}'")
    name, task, tid = hits[0]
    if not is_live(task):
        raise SystemExit(f"unigent: task {tid} is not a live change (its brief has no 'Live change: yes')")
    write(os.path.join(task, "confirmed.txt"), f"{datetime.date.today()} {note}".strip())
    ledger(root, tid, name, "confirmed", "live")
    print(f"confirmed: {name} {tid}")


def main(argv):
    if argv[:1] == ["build"] and len(argv) == 4:
        print(build_state(argv[1], argv[2], argv[3]))
        return
    root = home()
    if argv[:1] == ["scan"]:
        scan(root)
    elif argv[:1] == ["list"]:
        listing(root)
    elif argv[:1] == ["confirm"] and len(argv) >= 2:
        confirm(root, argv[1], " ".join(argv[2:]).replace("\n", " ")[:120])
    else:
        raise SystemExit("usage: unigent confirm <task> [note]   (also: livechg.py scan|list)")


if __name__ == "__main__":
    main(sys.argv[1:])
