#!/usr/bin/env python3
"""Personal usage report from the ledger and the lessons inbox only (stdlib only).

  report.py [--since YYYY-MM-DD]
  report.py --tokens [--since YYYY-MM-DD]   token cost instead, from transcript usage counters (tokens.py)

Counts and times: tasks per day and level, time to result, outcomes, queue reasons, follow-up rounds, pushes,
unreviewed lessons, and plain suggestions when a pattern is clear. It never reads briefs, results, logs or
transcripts, so the report holds no content. Writes nothing. Run with `python3 -I`.
"""
import collections
import datetime
import os
import re
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home  # noqa: E402
from trial_report import load_tasks, parse_time  # noqa: E402

# thresholds for a suggestion: both a count and a share, so one bad day does not shout
BUSY_MIN, BUSY_SHARE = 3, 0.5
CONFLICT_MIN = 2
INBOX_MIN = 10


def rows(path):
    out = []
    try:
        lines = open(path, encoding="utf-8").read().splitlines()
    except OSError:
        return out
    for line in lines:
        c = [x.strip() for x in line.strip().strip("|").split("|")]
        if len(c) >= 8 and parse_time(c[0], c[1]):
            out.append(c[:8])
    return out


def queue_reason(text):
    t = text.lower()
    for key in ("project busy", "daily cap", "concurrency cap", "amber", "usage mode", "an l3 task"):
        if t.startswith(key) or key in t[:40]:
            return key
    return t.split(":")[0][:30] or "other"


def unreviewed(path):
    try:
        return sum(1 for l in open(path, encoding="utf-8") if l.startswith("- [ ]"))
    except OSError:
        return 0


def main(argv):
    if "--tokens" in argv:
        import tokens
        tokens.main([a for a in argv if a != "--tokens"])
        return
    since = ""
    if argv:
        if len(argv) != 2 or argv[0] != "--since" or not parse_time(argv[1], "00:00"):
            raise SystemExit("usage: unigent report [--since YYYY-MM-DD]")
        since = argv[1]
    root = home()
    allrows = [r for r in rows(os.path.join(root, "ledger.md")) if r[0] >= since]
    span = f"since {since}" if since else "whole ledger"
    if not allrows:
        print(f"unigent report, {span}: no ledger rows")
        return
    tasks = {k: t for k, t in load_tasks(os.path.join(root, "ledger.md")).items()
             if t["start"] and t["start"].strftime("%Y-%m-%d") >= since}
    per_day = collections.Counter(t["start"].strftime("%Y-%m-%d") for t in tasks.values())
    per_level = collections.Counter(t["level"] for t in tasks.values())
    outcomes = collections.Counter(t["finished"][-1][1] for t in tasks.values() if t["finished"])
    open_tasks = sum(1 for t in tasks.values() if not t["finished"])
    mins = {}
    for k, t in tasks.items():
        if t["finished"]:
            mins.setdefault(t["level"], []).append((t["finished"][-1][0] - t["start"]).total_seconds() / 60)
    ev = collections.Counter(r[6] for r in allrows)
    queued = collections.Counter(queue_reason(r[7]) for r in allrows if r[6] == "queued")
    rounds = collections.Counter(r[2] for r in allrows if r[6] in ("followup", "followup-ready", "replied") and r[2] != "-")
    follow = sum(rounds.values())
    lessons = unreviewed(os.path.join(root, "knowledge", "inbox.md"))

    print(f"unigent report, {span}\n")
    print(f"Tasks: {len(tasks)} dispatched ({', '.join(f'{k} {v}' for k, v in sorted(per_level.items())) or '-'})")
    print("Per day: " + (", ".join(f"{d[5:]} {n}" for d, n in sorted(per_day.items())) or "-"))
    print("Outcomes: " + (", ".join(f"{k} {v}" for k, v in sorted(outcomes.items())) or "none finished")
          + (f", {open_tasks} not finished" if open_tasks else ""))
    print("Time to result (median): " + (", ".join(f"{k} {statistics.median(v):.0f} min" for k, v in sorted(mins.items())) or "-"))
    print("Queued: " + (f"{sum(queued.values())} (" + ", ".join(f"{k} {v}" for k, v in queued.most_common()) + ")" if queued else "0"))
    print(f"Follow-up rounds: {follow} on {len(rounds)} task(s)" + (f", most on one task {max(rounds.values())}" if rounds else ""))
    print(f"Pushes: {ev['pushed']}, pull requests: {ev['pr']}, merged: {ev['merged']}, live changes confirmed: {ev['confirmed']}")
    print(f"Unreviewed lessons: {lessons}")

    tips = []
    busy = queued.get("project busy", 0)
    if busy >= BUSY_MIN and busy >= BUSY_SHARE * max(1, sum(queued.values())):
        tips.append(f"{busy} tasks queued because the project was busy: batch related requests into one brief, or wait for the session to finish.")
    if ev["pr-conflict"] >= CONFLICT_MIN:
        tips.append(f"{ev['pr-conflict']} pull requests had conflicts: merge or rebase onto the base sooner, and keep tasks on one project from running side by side.")
    if lessons >= INBOX_MIN:
        tips.append(f"{lessons} lessons wait in the inbox: run `unigent lessons` and review the proposals.")
    if follow >= 3 and tasks and follow > len(tasks):
        tips.append("More follow-up rounds than tasks: put the 'Done when' checks in the brief before dispatching.")
    print("\nSuggestions: " + ("" if tips else "none, nothing stands out."))
    for t in tips:
        print(f"- {t}")


if __name__ == "__main__":
    main(sys.argv[1:])
