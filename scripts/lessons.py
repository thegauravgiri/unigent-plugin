#!/usr/bin/env python3
"""Review the lessons inbox: dedupe, group, and write proposals for the owner (stdlib only).

  lessons.py [--dry-run]

Reads knowledge/inbox.md (lines "- [ ] DATE · project · task · lesson (evidence: ...)"), removes duplicates, and
groups what is left by group and project. It writes drafts under knowledge/proposals/<date>/ and applies nothing:
  project-<name>.md   a draft addition to that project's instructions (CLAUDE.md)
  pattern-<slug>.md   a draft general pattern for knowledge/patterns/ (a lesson found in two or more projects
                      that belong to no group, or marked "general:")
  group-<group>.md    lessons from projects of a group stay in that group: nothing from a group becomes a global
                      pattern; sanitizing and promoting it is the owner's decision
Handled lines are marked "- [x]" with the proposal date, so the next run skips them. Run with `python3 -I`.
"""
import datetime
import difflib
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home  # noqa: E402

LINE = re.compile(r"^- \[( |x)\] (\d{4}-\d\d-\d\d) · ([^·]+?) · ([^·]+?) · (.*?)(?: \(evidence: ([^)]*)\))?\s*$")


def norm(t):
    return re.sub(r"\s+", " ", re.sub(r"[^a-z0-9 ]", " ", t.lower())).strip()


def slug(t):
    return "-".join(norm(t).split()[:6]) or "lesson"


def parse(lines):
    items = []
    for i, l in enumerate(lines):
        m = LINE.match(l.rstrip("\n"))
        if m and m.group(1) == " ":
            text = m.group(5).strip()
            items.append({"i": i, "date": m.group(2), "project": m.group(3).strip(), "task": m.group(4).strip(),
                          "text": text, "key": norm(re.sub(r"^general:\s*", "", text, flags=re.I)),
                          "general": bool(re.match(r"general:", text, re.I))})
    return items


def dedupe(items):
    """[{text, key, general, members: [item]}]: same text, or very close (ratio 0.9), counts as one lesson."""
    out = []
    for it in items:
        for u in out:
            if u["key"] == it["key"] or difflib.SequenceMatcher(None, u["key"], it["key"]).ratio() >= 0.9:
                u["members"].append(it)
                u["general"] = u["general"] or it["general"]
                break
        else:
            out.append({"text": re.sub(r"^general:\s*", "", it["text"], flags=re.I), "key": it["key"],
                        "general": it["general"], "members": [it]})
    return out


def groups_of(root):
    import reg
    return {r["Project"]: r["Group"] for r in reg.load()[3]}


def plan(items, group_of):
    """{filename: text} of proposals. Group isolation: what comes from a group's projects never leaves the group."""
    files, per = {}, {}
    for u in dedupe(items):
        projs = sorted({m["project"] for m in u["members"]})
        # members from a group's projects go to that group only; the rest are judged on their own
        for g in sorted({group_of.get(p, "-") for p in projs} - {"-"}):
            per.setdefault(("group", g), []).append((u, [p for p in projs if group_of.get(p, "-") == g]))
        free = [p for p in projs if group_of.get(p, "-") == "-"]
        if free and (u["general"] or len(free) >= 2):
            per.setdefault(("pattern", slug(u["text"])), []).append((u, free))
        elif free:
            per.setdefault(("project", free[0]), []).append((u, free))
    today = datetime.date.today()
    for (kind, name), entries in sorted(per.items()):
        if kind == "project":
            head = f"# Draft change to the instructions of {name}\n\nNot applied. Review, edit, then add to that project's CLAUDE.md yourself.\n\n"
        elif kind == "group":
            head = f"# Draft notes for group {name}\n\nNot applied. Lessons from this group's projects stay in the group. Edit groups/{name}/ yourself, then `unigent sync-groups {name}`.\n\n"
        else:
            head = "# Draft pattern\n\nNot applied. Seen in more than one project (none in a group). Review, reword, then move to knowledge/patterns/.\n\n"
        body = ""
        for u, projs in entries:
            ids = ", ".join(f"{m['task']} ({m['date']})" for m in u["members"] if m["project"] in projs)
            body += f"- {u['text']}\n  - from: {', '.join(projs)}; tasks: {ids}\n"
        files[f"{kind}-{name}.md"] = head + body
    return files


def main(argv):
    dry = argv == ["--dry-run"]
    if argv and not dry:
        raise SystemExit("usage: unigent lessons [--dry-run]")
    root = home()
    inbox = os.path.join(root, "knowledge", "inbox.md")
    try:
        lines = open(inbox, encoding="utf-8").read().split("\n")
    except OSError:
        print("lessons: no inbox yet")
        return
    items = parse(lines)
    if not items:
        print("lessons: nothing unreviewed")
        return
    files = plan(items, groups_of(root))
    uniq = len(dedupe(items))
    print(f"lessons: {len(items)} unreviewed, {uniq} after removing duplicates, {len(files)} proposal file(s)")
    d = os.path.join(root, "knowledge", "proposals", f"{datetime.date.today():%Y-%m-%d}")
    for name, text in files.items():
        print(f"  {os.path.join('knowledge', 'proposals', os.path.basename(d), name)}")
        if not dry:
            os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, name), "a", encoding="utf-8", newline="\n") as f:
                f.write(text + "\n")
    if dry:
        print("dry run: nothing written, nothing marked")
        return
    for it in items:
        lines[it["i"]] = lines[it["i"]].replace("- [ ]", "- [x]", 1) + f" → proposed {datetime.date.today()}"
    tmp = inbox + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    os.replace(tmp, inbox)
    print("Marked reviewed. Nothing was applied: read the proposals, then apply or delete them.")


if __name__ == "__main__":
    main(sys.argv[1:])
