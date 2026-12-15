#!/usr/bin/env python3
"""Results of the plan-critic trial, from the ledger alone (see docs/trial.md).

  trial_report.py                     every task in the ledger
  trial_report.py --since YYYY-MM-DD  only tasks first dispatched on or after that day

Compares tasks with "Helper: plan" to tasks marked "Trial: control", then applies the keep/drop rule that was
fixed before the trial. It reads ledger.md and usage-log.csv in the unigent home and writes nothing.
Run with `python3 -I`.
"""
import datetime
import os
import re
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home  # noqa: E402

# The rule. The numbers are starting guesses; change them before a trial, not after seeing its results.
MIN_CRITIQUES = 6       # fewer than this is too few to decide on
KEEP_ONE_IN = 3         # keep when at least 1 in 3 critiques changed the plan
DROP_ONE_IN = 6         # drop when fewer than 1 in 6 did
MAX_ADDED_MINUTES = 10  # and the median task took at most this much longer
REWORK_DAYS = 7


def parse_time(day, clock):
    try:
        return datetime.datetime.strptime(f"{day} {clock}", "%Y-%m-%d %H:%M")
    except ValueError:
        return None


def load_tasks(path):
    """{(project, task id): {...}} from the ledger's rows. Rows that do not parse are skipped."""
    tasks = {}
    try:
        with open(path, encoding="utf-8") as f:
            lines = f.read().splitlines()
    except OSError:
        return tasks
    for line in lines:
        c = [x.strip() for x in line.strip().strip("|").split("|")]
        at = parse_time(c[0], c[1]) if len(c) >= 8 else None
        if not at or c[2] in ("", "-"):
            continue
        t = tasks.setdefault((c[3], c[2]), {"start": None, "level": c[4], "finished": [], "helper": "", "control": False,
                                            "fixes": [], "critique": None})
        event, outcome = c[6], c[7]
        if event == "dispatched" and t["start"] is None:
            t["start"], t["level"] = at, c[4]
        elif event == "finished":
            t["finished"].append((at, outcome))
        elif event == "tags":
            tags = dict(x.split("=", 1) for x in outcome.split() if "=" in x)
            t["helper"] = tags.get("helper", t["helper"])
            t["control"] = t["control"] or tags.get("trial") == "control"
            if "fixes" in tags:
                t["fixes"].append((at, tags["fixes"]))
        elif event == "critique":
            m = re.match(r"blocking=(\d+) accepted=(\d+) changed=(yes|no)$", outcome)
            if m:
                t["critique"] = (int(m.group(1)), int(m.group(2)), m.group(3) == "yes")
    return tasks


def minutes(task):
    """From the first dispatch to the last finished row, or None while the task is not done."""
    if not task["finished"] or task["finished"][-1][1] != "done":
        return None
    return (task["finished"][-1][0] - task["start"]).total_seconds() / 60


def reworked(key, task, everything):
    """A later brief named this task in its Fixes line within 7 days of the task's last finish before it."""
    for (project, _), other in everything.items():
        for at, fixed in other["fixes"] if project == key[0] else []:
            before = [f for f, _ in task["finished"] if f <= at]
            if fixed == key[1] and before and at - before[-1] <= datetime.timedelta(days=REWORK_DAYS):
                return True
    return False


def median_minutes(group):
    done = [m for m in map(minutes, group.values()) if m is not None]
    return statistics.median(done) if done else None


def usage_trend(path, since):
    rows = []
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                c = line.strip().split(",")
                if len(c) == 5 and (not since or c[0][:10] >= since):
                    rows.append(c)
    except OSError:
        pass
    parts = []
    for i, label in ((3, "5-hour"), (4, "weekly")):
        vals = [float(r[i]) for r in rows if re.match(r"\d+(\.\d+)?$", r[i])]
        if vals:
            parts.append(f"{label} {vals[0]:.0f}% to {vals[-1]:.0f}% (highest {max(vals):.0f}%)")
    if not parts:
        return "not available (turn it on with: unigent usage --install)"
    return ", ".join(parts) + f", {len(rows)} readings. Other sessions and chat share these limits."


def decide(critic, control):
    """The keep/drop rule, as (verdict, reason)."""
    critiques = [t["critique"] for t in critic.values() if t["critique"]]
    n, hits = len(critiques), sum(1 for _, accepted, changed in critiques if accepted and changed)
    if not critic and not control:
        return "not enough data", "no task used the plan critic or was marked as a control"
    if n < MIN_CRITIQUES:
        return "OWNER", f"only {n} of the {MIN_CRITIQUES} critiques the rule needs. Read the critique.md files"
    share = f"{hits} of {n} critiques changed the plan"
    if hits * DROP_ONE_IN < n:
        return "DROP", f"{share}, fewer than 1 in {DROP_ONE_IN}"
    if hits * KEEP_ONE_IN < n:
        return "OWNER", f"{share}, between 1 in {DROP_ONE_IN} and 1 in {KEEP_ONE_IN}. Read the critique.md files"
    a, b = median_minutes(critic), median_minutes(control)
    if a is None or b is None:
        return "OWNER", f"{share}, but there are no finished tasks on both sides to compare the time"
    if a - b > MAX_ADDED_MINUTES:
        return "OWNER", f"{share}, but the median task took {a - b:.0f} min longer (limit {MAX_ADDED_MINUTES})"
    return "KEEP", f"{share}, and the median task took {a - b:+.0f} min compared with the control"


def main(argv):
    since = ""
    if argv:
        if len(argv) != 2 or argv[0] != "--since" or not parse_time(argv[1], "00:00"):
            raise SystemExit("usage: unigent trial-report [--since YYYY-MM-DD]")
        since = parse_time(argv[1], "00:00").strftime("%Y-%m-%d")
    root = home()
    everything = load_tasks(os.path.join(root, "ledger.md"))
    tasks = {k: t for k, t in everything.items()
             if t["start"] and t["level"] != "L0" and t["start"].strftime("%Y-%m-%d") >= since}
    span = f"since {since}" if since else "whole ledger"
    if not tasks:
        print(f"Plan-critic trial, {span}: not enough data (no tasks at L1 or above in the ledger)")
        return
    critic = {k: t for k, t in tasks.items() if t["helper"] == "plan"}
    control = {k: t for k, t in tasks.items() if t["control"] and t["helper"] != "plan"}
    groups = (critic, control, tasks)

    def line(label, cell):
        print(f"{label:<28}" + "".join(f"{cell(g) if g else '-':<16}" for g in groups).rstrip())

    def critiques(g):
        seen = [t["critique"] for t in g.values() if t["critique"]]
        return f"{sum(1 for _, a, c in seen if a and c)} of {len(seen)}" if seen else "-"

    def time_to_done(g):
        m = median_minutes(g)
        return "-" if m is None else f"{m:.0f} min"

    print(f"Plan-critic trial, {span}\n")
    print(f"{'':<28}{'plan critic':<16}{'control':<16}all L1+")
    line("Tasks", lambda g: str(len(g)))
    line("Critiques that changed it", critiques)
    line("Time to done (median)", time_to_done)
    line("Owner questions per task", lambda g: f"{sum(o == 'needs-input' for t in g.values() for _, o in t['finished']) / len(g):.1f}")
    line(f"Rework within {REWORK_DAYS} days", lambda g: f"{sum(reworked(k, t, everything) for k, t in g.items())} of {len(g)}")
    missing = sum(1 for t in critic.values() if not t["critique"])
    if missing:
        print(f"\nNote: {missing} plan-critic task(s) recorded no critique.md counts.")
    print(f"\nUsage trend: {usage_trend(os.path.join(root, 'usage-log.csv'), since)}")
    verdict, why = decide(critic, control)
    print(f"Decision: {verdict}. {why[0].upper() + why[1:]}.")


if __name__ == "__main__":
    main(sys.argv[1:])
