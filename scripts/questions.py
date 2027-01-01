#!/usr/bin/env python3
"""Show what waiting unigent sessions are asking the owner.

  questions.py                 every unigent session that is waiting for input, with its question
  questions.py --hook          for the orchestrator's UserPromptSubmit hook: prints hook JSON with the
                               questions as context: full text the first time a question is seen, with a
                               one-line reminder of the older ones beside it; prints nothing when nothing
                               is new, because the context is paid for again on every later turn

A session counts as waiting when `claude agents` shows it blocked (needs input) or done with a question
pending. The question is read from the session's transcript: a pending AskUserQuestion (questions and
options), a pending tool call waiting for permission, or else the last message of its turn.
Run with `python3 -I`.
"""
import glob
import hashlib
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home, inside  # noqa: E402
try:
    ROOT = home()
except SystemExit:
    if "--hook" in sys.argv:
        sys.exit(0)
    raise
import agy  # noqa: E402
import reg  # noqa: E402

SEEN = os.path.join(ROOT, "history", ".questions-seen")


def agents():
    try:
        out = subprocess.run(["claude", "agents", "--json", "--all"], capture_output=True, text=True, timeout=10).stdout
        data = json.loads(out or "[]")
    except Exception:
        data = []
    data += agy.entries(True)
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
    return "message", last_key, last_text.strip()[-8000:]


def agy_said(row, session_id):
    """agy keeps no transcript unigent reads: the final message of the run, else the task's result.md."""
    text = str(agy.read_json(agy.state_path(session_id)).get("response") or "")
    if not re.search(r"^[ \t>*_-]*Status[*_]*\s*:", text, re.M | re.I):
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "hooks"))
        import hook
        try:
            with open(os.path.join(hook.task_home(row["Path"], row["Task ID"]), "result.md"), encoding="utf-8") as f:
                text = f.read()
        except OSError:
            pass
    return "message", hashlib.sha1(text.encode("utf-8", "replace")).hexdigest()[:12], text.strip()[-8000:]


def waiting():
    _, _, _, rows = reg.load()
    by_session = {x["Session"]: x for r in rows for x in reg.records(r) if x["Session"] not in ("-", "")}
    many = {r["Project"] for r in rows if sum(x["Session"] not in ("-", "") for x in reg.records(r)) > 1}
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
        if s.get("tool") == "agy":
            kind, key, text = agy_said(row, s["id"])
        else:
            path = transcript(s.get("sessionId", ""))
            if not path:
                continue
            kind, key, text = pending(path)
        if kind == "message":
            m = re.search(r"^[ \t>*_-]*Status[*_]*\s*:[*_`\s]*([A-Za-z-]+(?: [A-Za-z]+)?)", text, re.M | re.I)
            word = re.sub(r"[ -]", "", m.group(1).lower()) if m else ""
            if word.startswith("done"):
                continue  # a finished result is reported through status and result.md, never shown as a question
            q = re.search(r"^[ \t>*_-]*Question[*_]*\s*:[*_]*\s*([\s\S]*?)(?=^[ \t>*_-]*(?:Lesson candidate|Next step|Evidence|Files changed|Branch|Verify|Open questions)[*_]*\s*:|\Z)",
                          text, re.M | re.I)
            if word.startswith(("needsinput", "blocked")):
                kind = "question"
                if q and q.group(1).strip():
                    text = q.group(1).strip()[:3000]
                else:  # a result that needs the owner but names no question: show its summary
                    sm = re.search(r"^[ \t>*_-]*Summary[*_]*\s*:[*_]*\s*(.+)$", text, re.M | re.I)
                    text = f"(needs input, no Question block) {(sm.group(1).strip() if sm else text)[:3000]}"
            elif state == "done":
                continue  # ended normally without asking anything
        live = bool(s.get("pid")) and s.get("status") == "idle"
        out.append({"project": row["Project"], "id": s["id"], "task": row["Task ID"], "kind": kind,
                    "key": f"{s['id']}:{key}", "text": text, "name": s.get("name", ""), "live": live,
                    "pick": f" --session {s['id']}" if row["Project"] in many else "",
                    "sent": f" {s['id']}" if row["Project"] in many else ""})
    return out


def main():
    if "--hook" in sys.argv:
        try:
            cwd = json.load(sys.stdin).get("cwd") or os.getcwd()
        except ValueError:
            cwd = os.getcwd()
        if not inside(cwd, ROOT):
            return  # only the orchestrator session gets task questions
    items = waiting()
    if "--hook" not in sys.argv:
        if not items:
            print("No session is waiting for you.")
        for x in items:
            label = {"question": "asks", "permission": "needs permission", "message": "is waiting"}[x["kind"]]
            how = (f"answer: SendMessage to {x['name']}" if x["live"] else f"answer: unigent reply {x['project']} \"<answer>\"{x['pick']}")
            print(f"## {x['project']} (session {x['id']}, task {x['task']}) {label} [{how}]:\n{x['text']}\n")
        return
    if not items:
        return
    seen = set(open(SEEN).read().split()) if os.path.isfile(SEEN) else set()
    parts, new = [], False
    for x in items:
        if x["key"] in seen:
            parts.append(f"- Still waiting: {x['project']} (session {x['id']}).")
        else:
            tag = f" [live: {x['name']}]" if x["live"] else ""
            parts.append(f"- NEW from {x['project']} (session {x['id']}, task {x['task']}){tag}, {x['kind']}:\n{x['text']}")
            seen.add(x["key"])
            new = True
    if not new:
        return
    os.makedirs(os.path.dirname(SEEN), exist_ok=True)
    with open(SEEN, "w") as f:
        f.write("\n".join(sorted(seen)))
    ctx = ("Task sessions are waiting for the owner. Before anything else in your reply, show each NEW item to "
           "the owner word for word (with its options), and list the still-waiting ones in one line. Answer only "
           "after the owner does, with their words, never for them: for a [live] session call SendMessage to its "
           "name with the message 'Reply from the owner (relayed by the orchestrator): <their words, verbatim>', then run "
           "unigent reply --sent <project>; "
           "otherwise run unigent reply <project> \"<their words>\". When a project has several sessions, add the "
           "session ID: unigent reply --sent <project> <session>, or unigent reply <project> \"<their words>\" "
           "--session <session>. A permission prompt is approved with "
           "`claude attach <id>`.\n" + "\n".join(parts))
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": ctx}}))


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # a hook must never block the owner's message
        if "--hook" not in sys.argv:
            raise
        sys.exit(0)
