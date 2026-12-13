#!/usr/bin/env python3
"""Show what waiting unigent sessions are asking the owner.

  questions.py                 every unigent session that is waiting for input, with its question
  questions.py --hook          for the orchestrator's UserPromptSubmit hook: prints hook JSON with the
                               questions as context, full text the first time a question is seen and a
                               one-line reminder after that; prints nothing when no session is waiting

A session counts as waiting when `claude agents` shows it blocked (needs input) or done with a question
pending. The question is read from the session's transcript: a pending AskUserQuestion (questions and
options), a pending tool call waiting for permission, or else the last message of its turn.
Run with `python3 -I`.
"""
import glob
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home  # noqa: E402
try:
    ROOT = home()
except SystemExit:
    if "--hook" in sys.argv:
        sys.exit(0)
    raise
import reg  # noqa: E402

SEEN = os.path.join(ROOT, "history", ".questions-seen")


def agents():
    try:
        out = subprocess.run(["claude", "agents", "--json", "--all"], capture_output=True, text=True, timeout=10).stdout
        data = json.loads(out or "[]")
    except Exception:
        return []
    # Same rule as agents_json in lib.sh: an idle process still marked "working" has finished its turn.
    for s in data:
        if s.get("kind") == "background" and s.get("state") == "working" and s.get("status") == "idle":
            s["state"] = "done"
    return data


def transcript(session_id):
    hits = glob.glob(os.path.join(os.path.expanduser("~/.claude/projects"), "*", session_id + ".jsonl"))
    return hits[0] if hits else None


def pending(path):
    """Return (kind, key, text) for what the session is waiting on."""
    tool_uses, results, last_text, last_key = {}, set(), "", ""
    for line in open(path, encoding="utf-8"):
        try:
            d = json.loads(line)
        except ValueError:
            continue
        msg = d.get("message") or {}
        content = msg.get("content")
        if d.get("type") == "assistant" and isinstance(content, list):
            texts = [c.get("text", "") for c in content if c.get("type") == "text" and c.get("text", "").strip()]
            if texts:
                last_text, last_key = "\n".join(texts), d.get("uuid", "")
            for c in content:
                if c.get("type") == "tool_use":
                    tool_uses[c["id"]] = c
        elif d.get("type") == "user" and isinstance(content, list):
            for c in content:
                if c.get("type") == "tool_result":
                    results.add(c.get("tool_use_id"))
    open_calls = [t for i, t in tool_uses.items() if i not in results]
    if open_calls:
        t = open_calls[-1]
        inp = t.get("input") or {}
        if t.get("name") == "AskUserQuestion":
            lines = []
            for q in inp.get("questions", []):
                lines.append(q.get("question", ""))
                for o in q.get("options", []):
                    lines.append(f"  - {o.get('label', '')}: {o.get('description', '')}")
            return "question", t["id"], "\n".join(lines)
        detail = inp.get("command") or inp.get("file_path") or json.dumps(inp)[:200]
        return "permission", t["id"], f"wants to run {t.get('name')}: {detail}"
    return "message", last_key, last_text.strip()[-1500:]


def waiting():
    _, _, _, rows = reg.load()
    by_session = {r["Session"]: r for r in rows if r["Session"] not in ("-", "")}
    out = []
    for s in agents():
        if s.get("kind") != "background" or s.get("id") not in by_session:
            continue
        row = by_session[s["id"]]
        if not (s.get("name", "").startswith(row["Project"] + "-")):
            continue
        state = s.get("state")
        if state not in ("blocked", "done"):
            continue
        path = transcript(s.get("sessionId", ""))
        if not path:
            continue
        kind, key, text = pending(path)
        if state == "done" and kind == "message":
            continue  # finished normally: that is a result, not a question
        out.append({"project": row["Project"], "id": s["id"], "task": row["Task ID"], "kind": kind,
                    "key": f"{s['id']}:{key}", "text": text})
    return out


def main():
    if "--hook" in sys.argv:
        try:
            cwd = json.load(sys.stdin).get("cwd") or os.getcwd()
        except ValueError:
            cwd = os.getcwd()
        root = os.path.realpath(ROOT)
        if not (os.path.realpath(cwd) == root or os.path.realpath(cwd).startswith(root + os.sep)):
            return  # only the orchestrator session gets task questions
    items = waiting()
    if "--hook" not in sys.argv:
        if not items:
            print("No session is waiting for you.")
        for x in items:
            label = {"question": "asks", "permission": "needs permission", "message": "is waiting"}[x["kind"]]
            print(f"## {x['project']} (session {x['id']}, task {x['task']}) {label}:\n{x['text']}\n")
        return
    if not items:
        return
    seen = set(open(SEEN).read().split()) if os.path.isfile(SEEN) else set()
    parts = []
    for x in items:
        if x["key"] in seen:
            parts.append(f"- Still waiting: {x['project']} (session {x['id']}).")
        else:
            parts.append(f"- NEW from {x['project']} (session {x['id']}, task {x['task']}), {x['kind']}:\n{x['text']}")
            seen.add(x["key"])
    os.makedirs(os.path.dirname(SEEN), exist_ok=True)
    with open(SEEN, "w") as f:
        f.write("\n".join(sorted(seen)))
    ctx = ("Task sessions are waiting for the owner. Before anything else in your reply, show each NEW item to "
           "the owner word for word (with its options), and list the still-waiting ones in one line. "
           "To answer, run scripts/reply.sh <project> \"<the owner's answer, verbatim>\" only after the owner "
           "answers; never answer for them. A permission request is approved with `claude attach <id>`.\n"
           + "\n".join(parts))
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": ctx}}))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # a hook must never block the owner's message
        if "--hook" not in sys.argv:
            raise
        sys.exit(0)
