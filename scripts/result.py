#!/usr/bin/env python3
"""The lines of a task's result that a report needs, in one short output.

  result.py <project> [task]     task: a task ID or session ID; default the project's latest task

Prints the result's Status, Summary, Evidence, decision (Question, Open questions), Next step, Verify, Branch and
Live change lines, and the proof PDF when there is one. Collects the files from the session's worktree first.
Run with `python3 -I`.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
sys.path.insert(1, os.path.join(sys.path[0], "hooks"))
import hook  # noqa: E402
import reg  # noqa: E402

# label in the result -> label here; anything else (files changed, lesson candidate) is left out
SHOW = {"status": "Status", "summary": "Summary", "evidence": "Checks", "question": "Question",
        "open questions": "Decide", "next step": "Next", "verify": "Verify", "branch": "Branch",
        "live change": "Live change"}
LABEL = (r"(Status|Summary|Evidence|Files changed|Branch|Verify|Question|Open questions|"
         r"Next step|Live change|Lesson candidate)[*_]*[ \t]*:[*_]*[ \t]*(.*)$")
MAX = 700   # a result is meant to be short; a runaway field must not flood the report. A question is never cut.


def fields(text):
    out, name = {}, None
    # "- status: 200" under Evidence, or "- wait: hold" under Question, is that field's text and not a new one:
    # a bullet starts a field only in a result that writes all of them that way, and a field is read once
    bulleted = not re.search(r"^[>*_]*Status[*_]*[ \t]*:", text, re.M | re.I)
    label = re.compile((r"^[ \t>*_-]*" if bulleted else r"^[>*_]*") + LABEL, re.I)
    for line in text.splitlines():
        m = label.match(line)
        if m and m.group(1).lower() not in out:
            name = m.group(1).lower()
            out[name] = [m.group(2)]
        elif line.startswith("#"):
            name = None
        elif name and line.strip():
            out[name].append(line.rstrip())
    return {k: "\n".join(v).strip() for k, v in out.items()}


def main(argv):
    if len(argv) not in (1, 2):
        raise SystemExit("usage: unigent result <project> [task]")
    row = reg.find(reg.load()[3], argv[0])
    if not row:
        raise SystemExit(f"unigent: unknown project: {argv[0]}")
    rec = row
    if len(argv) == 2:
        rec = reg.pick(row, argv[1])
        if not rec:   # an earlier task, no longer in the registry
            if not re.match(r"\d{8}-\d{4}-[\w-]+$", argv[1]) or not os.path.isdir(hook.task_home(row["Path"], argv[1])):
                raise SystemExit(f"unigent: {argv[0]} has no task or session '{argv[1]}'")
            rec = dict(row, **{"Task ID": argv[1]})
    tid = rec["Task ID"]
    if tid in ("-", ""):
        raise SystemExit(f"unigent: {argv[0]} has no task yet")
    try:
        hook.sync_task(rec)
    except Exception:
        pass   # an older collected copy is better than no report
    folder = hook.task_home(row["Path"], tid)
    print(f"{argv[0]} · {tid}")
    try:
        with open(os.path.join(folder, "result.md"), encoding="utf-8", errors="replace") as f:
            found = fields(f.read())
    except OSError:
        print("No result yet.")
        return
    for key, label in SHOW.items():
        value = found.get(key, "")
        if not value or (key in ("open questions", "question") and value.lower().rstrip(".") == "none"):
            continue
        if key != "question" and len(value) > MAX:
            value = value[:MAX] + f" … (cut; full text in {os.path.join(folder, 'result.md')})"
        print(f"{label}: {value}")
    pdf = os.path.join(folder, "proof", "screenshots.pdf")
    if os.path.isfile(pdf):
        print(f"Proof: {pdf}")


if __name__ == "__main__":
    main(sys.argv[1:])
