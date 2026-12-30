#!/usr/bin/env python3
"""PreToolUse(Bash/PowerShell) guard for unigent task sessions, installed per session by dispatch.

Prose rules can be skipped by a model; this cannot. It denies:
  - force pushes (--force, -f, --force-with-lease, +refspec), --mirror, --all, deleting remote branches
  - pushes to shared branches: main, master, dev, develop, development, staging, production, prod, release*
  - `unigent approve` (the owner's signed approval) and reading the approval key: a model must never approve
    for the owner. `--verify` and `--list` stay allowed. With --approve-only (the orchestrator's hook) only this
    part runs; the push rules stay as they are there.
  - the project's shared working branch (--shared=<branch>) counts as a shared branch, and `unigent release`
    (which moves the base branch) is the owner's or the orchestrator's, not a task session's
  - pushing tags in bulk (--tags), and `gh pr merge` / `gh repo delete`
  - `git add -f` or `git commit` that would put a capture file (.agent/tasks/<id>/proof/) into history
  - with --records-local (the project keeps task records out of git): `git add` or `git commit` that would put an
    added or changed file under .agent/ into a commit. Removing such files stays allowed.
A plain push of the task's own branch stays possible: the owner can ask for it.
Reads the hook JSON on stdin; prints a deny decision or nothing. Never blocks on its own errors.
"""
import json
import os
import re
import shlex
import subprocess
import sys

SHARED = re.compile(r"^(refs/heads/)?(main|master|dev|develop|development|staging|production|prod|trunk"
                    r"|release/.+|release-\d.*|release)$", re.I)
EXTRA = {a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--shared=")}
RECORDS_LOCAL = "--records-local" in sys.argv[1:]
RECORDS_PATH = re.compile(r"(^|/)\.agent/")
PROOF_PATH = re.compile(r"(^|/)\.agent/tasks/[^/]+/proof/")
WRAPPERS = {"command", "env", "sudo", "exec", "time", "nohup", "nice", "xargs", "eval", "builtin", "doas"}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}


def strip_heredocs(cmd):
    """Drop heredoc bodies (commit messages and the like) so their text is not read as commands."""
    out, lines, i = [], cmd.split("\n"), 0
    while i < len(lines):
        line = lines[i]
        out.append(line)
        m = re.search(r"<<-?\s*['\"]?(\w+)['\"]?", line)
        if m:
            end = m.group(1)
            i += 1
            while i < len(lines) and lines[i].strip() != end:
                i += 1
        i += 1
    return "\n".join(out)


def split_commands(cmd):
    return [c.strip() for c in re.split(r"(?:&&|\|\||;|\||\n|\$\(|`)", strip_heredocs(cmd)) if c.strip()]


def current_branch(cwd):
    try:
        return subprocess.run(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=cwd or None,
                              capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        return ""


def check_push(args, cwd=None):
    opts = [a for a in args if a.startswith("-")]
    pos = [a for a in args if not a.startswith("-")]
    for o in opts:
        if o in ("--mirror", "--all", "--tags", "--delete", "--prune") or o.startswith("--force"):
            return f"git push {o} is not allowed in unigent task sessions"
        if not o.startswith("--") and set(o[1:]) & {"f", "d"}:  # -f, -d, and bundles such as -uf
            return f"git push {o} (force or delete) is not allowed in unigent task sessions"
    refs = pos[1:]  # pos[0] is the remote
    cur = None
    for r in refs or [""]:
        if r.startswith("+"):
            return "force-pushing a refspec (+ref) is not allowed"
        if r.startswith(":"):
            return "deleting a remote branch is not allowed"
        src, _, dst = r.partition(":")
        dst = dst or src
        if dst in ("", "HEAD", "@") or src in ("HEAD", "@") and not _:
            cur = cur if cur is not None else current_branch(cwd)
            dst = cur if dst in ("", "HEAD", "@") else dst
        if dst and (SHARED.match(dst) or re.sub(r"^refs/heads/", "", dst) in EXTRA):
            return f"pushing to the shared branch '{dst}' is not allowed; push the task branch and let the owner merge"
    return None


def git_lines(cwd, *args):
    try:
        r = subprocess.run(["git", "-c", "core.quotePath=false"] + list(args), cwd=cwd or None,
                           capture_output=True, text=True, timeout=5)
        return r.stdout.splitlines()
    except Exception:
        return []


def check_records(sub, args, cwd=None):
    """Would this `git add` / `git commit` put a task record into history? git itself says which paths."""
    if sub in ("add", "stage"):
        # a dry run lists what would be staged, whatever form the paths take (-A, ., globs, -f)
        paths = [m.group(1) for m in (re.match(r"add '(.*)'$", line)
                                      for line in git_lines(cwd, "add", "--dry-run", *args)) if m]
    else:
        paths = git_lines(cwd, "diff", "--cached", "--name-only", "--diff-filter=d")
        if any(a in ("--all", ".") or ".agent" in a or re.match(r"-[a-zA-Z]*a", a) for a in args):
            paths += git_lines(cwd, "diff", "--name-only", "--diff-filter=d")   # -a or a pathspec takes these too
    hit = next((p for p in paths if RECORDS_PATH.search(p)), None)
    if hit:
        return (f"this project keeps task records out of git (Records local), so '{hit}' must not be committed; "
                "leave .agent/ unstaged (`git restore --staged -- .agent` takes it out of the index)")
    return None


def check_proof(sub, args, cwd=None):
    """Capture files are git-ignored; only a forced add, or a commit of one already staged, could take them."""
    if sub in ("add", "stage"):
        if not any(a == "--force" or re.match(r"-[a-zA-Z]*f", a) for a in args):
            return None
        paths = [m.group(1) for m in (re.match(r"add '(.*)'$", line)
                                      for line in git_lines(cwd, "add", "--dry-run", *args)) if m]
    else:
        paths = git_lines(cwd, "diff", "--cached", "--name-only", "--diff-filter=d")
    hit = next((p for p in paths if PROOF_PATH.search(p)), None)
    if hit:
        return f"'{hit}' is a capture file (proof of output), which is never committed; leave it unstaged"
    return None


def words_of(c):
    try:
        w = shlex.split(c, posix=True)
    except ValueError:
        w = c.split()
    w = [x.lstrip("({").rstrip(")}") for x in w]
    w = [x for x in w if x]
    while w and (re.match(r"^\w+=", w[0]) or w[0] in WRAPPERS or w[0] in ("timeout",) or
                 (w[0].startswith("-") and len(w) > 1)):
        if w[0] == "timeout" and len(w) > 1:
            w = w[1:]
            while w and (w[0].startswith("-") or re.match(r"^\d+[smhd]?$", w[0])):
                w = w[1:]
            continue
        w = w[1:]
    return w


def check_approve(words, raw):
    name = words[0].rsplit("/", 1)[-1]
    if "approval.key" in raw:
        return "the approval key is never read by a session; run `unigent approve --verify <task folder>` instead"
    rest = words[1:]
    if name.startswith("python") or name == "py":
        rest = [w for w in rest if w != "-I"]
        if rest and rest[0].rsplit("/", 1)[-1] == "approve.py":
            rest = ["approve"] + rest[1:]
        else:
            return None
    elif name != "unigent":
        return None
    if rest and rest[0] == "approve" and (len(rest) < 2 or rest[1] not in ("--verify", "--list")):
        return "`unigent approve` is the owner's own command (a terminal, or `!` in the prompt); tell the owner the exact command instead"
    return None


def verdict(cmd, cwd=None, depth=0, approve_only=False):
    for c in split_commands(cmd):
        words = words_of(c)
        if not words:
            continue
        name = words[0].rsplit("/", 1)[-1]
        if "approval.key" in c or name in ("unigent", "python", "python3", "py") or name.startswith("python"):
            why = check_approve(words, c)
            if why:
                return why
        if approve_only:
            if name in SHELLS and depth < 3:
                for k, w in enumerate(words[1:-1], 1):
                    if w == "-c" or (w.startswith("-") and "c" in w and not w.startswith("--")):
                        why = verdict(words[k + 1], cwd, depth + 1, True)
                        if why:
                            return why
                        break
            continue
        if name == "unigent" and words[1:2] == ["release"]:
            return "`unigent release` is the owner's call (or the orchestrator's when the owner asks), not a task session's"
        if name in SHELLS and depth < 3:
            for k, w in enumerate(words[1:-1], 1):
                if w == "-c" or (w.startswith("-") and "c" in w and not w.startswith("--")):
                    why = verdict(words[k + 1], cwd, depth + 1, approve_only)
                    if why:
                        return why
                    break
            continue
        if name == "git":
            rest, here = words[1:], cwd
            while rest and rest[0].startswith("-"):  # git -C path, -c k=v
                if rest[0] == "-C" and len(rest) > 1:
                    here = rest[1] if os.path.isabs(rest[1]) or not cwd else os.path.join(cwd, rest[1])
                rest = rest[2:] if rest[0] in ("-C", "-c") else rest[1:]
            if rest and rest[0] == "push":
                why = check_push(rest[1:], here)
                if why:
                    return why
            if rest and rest[0] in ("add", "stage", "commit"):
                why = check_proof(rest[0], rest[1:], here)
                if why:
                    return why
            if RECORDS_LOCAL and rest and rest[0] in ("add", "stage", "commit"):
                why = check_records(rest[0], rest[1:], here)
                if why:
                    return why
        if name == "gh" and words[1:3] in (["pr", "merge"], ["repo", "delete"]):
            return f"`gh {' '.join(words[1:3])}` is the owner's call, not a task session's"
    return None


def main():
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return
    inp = data.get("tool_input") or {}
    cmd = inp.get("command") or ""
    why = verdict(cmd, data.get("cwd"), approve_only="--approve-only" in sys.argv[1:]) if isinstance(cmd, str) else None
    if why:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                                 "permissionDecisionReason": f"unigent guard: {why}."}}))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
