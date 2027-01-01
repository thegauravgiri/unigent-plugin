#!/usr/bin/env python3
"""Hooks of an agy task session, installed per launch by scripts/agy.py.

  agy_guard.py mark <file>       PreInvocation: leave the marker that proves these hooks were loaded
  agy_guard.py pre [flags]       PreToolUse: an allowlist. File reading, editing, search and shell commands pass
                                 (commands after guard.py's verdict, and never a push); every other tool is denied,
                                 MCP tools included, because they carry their own credentials.

Flags: --root=<unigent home>, and guard.py's own --shared=<branch> and --records-local.
Unlike the Claude guard it denies on its own errors: agy would otherwise run the call unchecked.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import guard  # noqa: E402  (reads --shared and --records-local from argv)

WRITE = {"write_file", "edit_file", "multi_replace_file_content", "replace_file_content", "sed_file",
         "notebook_edit", "write_to_file"}
READ = {"read_file", "view_file", "list_dir", "find_by_name", "grep_search", "command_status", "finish", "wait",
        "wait_5_seconds"}
ASK = {"ask_question", "ask_permission", "ask_custom_permission"}
UNIGENT_OK = {"proof", "baseline", "result", "template", "version", "path", "help", "questions", "status"}
TAMPER = re.compile(r"GIT_ALLOW_PROTOCOL|GH_CONFIG_DIR|GH_TOKEN|GITHUB_TOKEN|unigent-guard|protocol\.\w+\.allow"
                    r"|approval\.key")


def command_verdict(cmd, cwd, depth=0):
    if TAMPER.search(cmd):
        return "this would change what guards the session"
    why = guard.verdict(cmd, cwd)
    if why:
        return why
    for c in guard.split_commands(cmd):
        words = guard.words_of(c)
        if not words:
            continue
        name = words[0].rsplit("/", 1)[-1]
        if name in guard.SHELLS and depth < 3:
            for k, w in enumerate(words[1:-1], 1):
                if w.startswith("-") and "c" in w and not w.startswith("--"):
                    return command_verdict(words[k + 1], cwd, depth + 1)
        if name == "git":
            rest = words[1:]
            while rest and rest[0].startswith("-"):
                rest = rest[2:] if rest[0] in ("-C", "-c") else rest[1:]
            if rest and rest[0] in ("push", "send-pack"):
                return "agy tasks never push; say in the result that a push is due"
        if name == "gh":
            return "gh is not available to agy tasks"
        if name == "unigent" and words[1:3] != ["approve", "--verify"] and (words[1:2] or ["help"])[0] not in UNIGENT_OK:
            return f"`unigent {words[1]}` is not for an agy task session"
    return None


def inside(path, folder):
    path, folder = os.path.realpath(path), os.path.realpath(folder)
    return path == folder or path.startswith(folder + os.sep)


def verdict(data, flags):
    call = data.get("toolCall") or {}
    name, args = call.get("name") or "", call.get("args") or {}
    cwd = data.get("cwd") or (data.get("workspacePaths") or [""])[0] or None
    if name == "run_command":
        cmd = args.get("CommandLine") or args.get("command")
        if not isinstance(cmd, str):
            return "unigent cannot read this command, so it cannot check it"
        return command_verdict(cmd, args.get("Cwd") or cwd)
    if name in WRITE:
        root = next((f[7:] for f in flags if f.startswith("--root=")), "")
        code = os.path.dirname(os.path.dirname(HERE))
        for key, v in args.items():
            if not isinstance(v, str) or not re.search(r"path|file$|target|uri", key, re.I) or "\n" in v:
                continue
            p = v[7:] if v.startswith("file://") else v
            p = p if os.path.isabs(p) else os.path.join(cwd or ".", p)
            if {".agents", ".git"} & set(os.path.realpath(p).split(os.sep)) or (root and inside(p, root)) or inside(p, code):
                return "agent settings, the guard and unigent's own files are not edited by a task"
        return None
    if name in READ:
        return None
    if name in ASK:
        return ("nobody watches this run: put the question in result.md with 'Status: needs input' and a "
                "'Question:' block, then end your turn")
    return f"the tool {name or '?'} is not available to agy tasks in unigent"


def main(argv):
    if argv[1] == "mark":
        with open(argv[2], "w"):
            pass
        print("{}")
        return
    try:
        why = verdict(json.load(sys.stdin), argv[2:])
    except Exception as e:
        why = f"the guard failed ({type(e).__name__}), so the call is refused"
    print(json.dumps({"decision": "deny", "reason": f"unigent guard: {why}."} if why else {}))


if __name__ == "__main__":
    main(sys.argv)
    sys.exit(0)
