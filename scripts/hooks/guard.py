#!/usr/bin/env python3
"""PreToolUse(Bash/PowerShell) guard for unigent task sessions, installed per session by dispatch.

Prose rules can be skipped by a model; this cannot. It denies:
  - force pushes (--force, -f, --force-with-lease, +refspec), --mirror, --all, deleting remote branches
  - pushes to shared branches: main, master, dev, develop, development, staging, production, prod, release*
  - pushing tags in bulk (--tags), and `gh pr merge` / `gh repo delete`
A plain push of the task's own branch stays possible: the owner can ask for it.
Reads the hook JSON on stdin; prints a deny decision or nothing. Never blocks on its own errors.
"""
import json
import re
import shlex
import subprocess
import sys

SHARED = re.compile(r"^(refs/heads/)?(main|master|dev|develop|development|staging|production|prod|release(/.*|-.*)?)$")


def split_commands(cmd):
    # good enough for shell one-liners: split on ; && || | and newlines, keep each simple command
    return [c.strip() for c in re.split(r"(?:&&|\|\||;|\||\n)", cmd) if c.strip()]


def check_push(args, cwd=None):
    opts = [a for a in args if a.startswith("-")]
    pos = [a for a in args if not a.startswith("-")]
    for o in opts:
        if o in ("-f", "--force", "--mirror", "--all", "--tags", "--delete", "-d", "--prune") or o.startswith("--force"):
            return f"git push {o} is not allowed in unigent task sessions"
    refs = pos[1:]  # pos[0] is the remote
    if not refs:  # bare `git push [remote]` pushes the current branch
        try:
            cur = subprocess.run(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=cwd or None,
                                 capture_output=True, text=True, timeout=5).stdout.strip()
        except Exception:
            cur = ""
        if cur and SHARED.match(cur):
            return f"this would push the shared branch '{cur}'; push the task branch and let the owner merge"
    for r in refs:
        if r.startswith("+"):
            return "force-pushing a refspec (+ref) is not allowed"
        if r.startswith(":"):
            return "deleting a remote branch is not allowed"
        dst = r.split(":", 1)[1] if ":" in r else r
        if SHARED.match(dst):
            return f"pushing to the shared branch '{dst}' is not allowed; push the task branch and let the owner merge"
    return None


def verdict(cmd, cwd=None):
    for c in split_commands(cmd):
        try:
            words = shlex.split(c, posix=True)
        except ValueError:
            words = c.split()
        # drop leading env assignments and wrappers
        while words and (re.match(r"^\w+=", words[0]) or words[0] in ("command", "env", "sudo", "exec", "time")):
            words = words[1:]
        if not words:
            continue
        if words[0] == "git":
            rest = words[1:]
            while rest and rest[0].startswith("-"):  # git -C path, -c k=v
                rest = rest[2:] if rest[0] in ("-C", "-c") else rest[1:]
            if rest and rest[0] == "push":
                why = check_push(rest[1:], cwd)
                if why:
                    return why
        if words[0] == "gh" and words[1:3] in (["pr", "merge"], ["repo", "delete"]):
            return f"`gh {' '.join(words[1:3])}` is the owner's call, not a task session's"
    return None


def main():
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return
    inp = data.get("tool_input") or {}
    cmd = inp.get("command") or ""
    why = verdict(cmd, data.get("cwd")) if isinstance(cmd, str) else None
    if why:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                                 "permissionDecisionReason": f"unigent guard: {why}."}}))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
