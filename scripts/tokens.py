#!/usr/bin/env python3
"""Token cost of unigent's sessions, from the usage counters in Claude Code's transcripts (stdlib only).

  unigent report --tokens [--since YYYY-MM-DD]

One row for the orchestrator (sessions started in the unigent home) and one per task level (sessions named
<project>-<task>-L<n>), each with its subagents on a row of their own. Other sessions are not counted. It reads
only counters, the model, the time, the session name and folder: never message text. Writes nothing.
"""
import datetime
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import canon, home  # noqa: E402

PRICE_SOURCE = "https://platform.claude.com/docs/en/about-claude/pricing"
PRICE_DATE = "2026-12-28"
# USD per million tokens: input, 5-minute cache write, 1-hour cache write, cache read, output
PRICES = {
    "claude-fable-5-2": (8, 10, 16, 0.20, 40), "claude-mythos-5-2": (8, 10, 16, 0.20, 40),
    "claude-fable-5-1": (10, 12.5, 20, 0.25, 50), "claude-mythos-5-1": (10, 12.5, 20, 0.25, 50),
    "claude-fable-5": (10, 12.5, 20, 1, 50), "claude-mythos-5": (10, 12.5, 20, 1, 50),
    "claude-opus-5-6": (4, 5, 8, 0.20, 20), "claude-opus-5-5": (4, 5, 8, 0.20, 20),
    "claude-opus-5": (5, 6.25, 10, 0.50, 25), "claude-opus-4-8": (5, 6.25, 10, 0.50, 25),
    "claude-opus-4-7": (5, 6.25, 10, 0.50, 25), "claude-opus-4-6": (5, 6.25, 10, 0.50, 25),
    "claude-opus-4-5": (5, 6.25, 10, 0.50, 25),
    "claude-sonnet-5-6": (2, 2.5, 4, 0.10, 10), "claude-sonnet-5-5": (2, 2.5, 4, 0.10, 10),
    "claude-sonnet-5": (2, 2.5, 4, 0.20, 10), "claude-sonnet-4-6": (3, 3.75, 6, 0.30, 15),
    "claude-sonnet-4-5": (3, 3.75, 6, 0.30, 15),
    "claude-haiku-5-5": (0.10, 0.125, 0.20, 0.01, 0.50), "claude-haiku-4-5": (1, 1.25, 2, 0.10, 5),
}
# Haiku 5.5 is priced by the length of each prompt
LONG = {"claude-haiku-5-5": (100_000, (0.50, 0.625, 1, 0.05, 2.50))}
FAST = {"claude-fable-5-2": (16, 80), "claude-mythos-5-2": (16, 80), "claude-opus-5-6": (8, 40),
        "claude-opus-5-5": (8, 40), "claude-opus-5": (10, 50)}
US_ONLY = 1.1
SEARCH = 0.01   # per web search
TASK = re.compile(r"-\d{8}-\d{4}-.+-(L[0-3])$")


def model_key(model):
    return re.sub(r"-\d{8}$", "", re.sub(r"\[1m\]$", "", model or ""))


def num(d, key):
    v = d.get(key)
    return v if isinstance(v, (int, float)) else 0


def counters(u):
    """(input, 5m write, 1h write, cache read, output) tokens of one request."""
    split = u.get("cache_creation") if isinstance(u.get("cache_creation"), dict) else {}
    w5, w1 = num(split, "ephemeral_5m_input_tokens"), num(split, "ephemeral_1h_input_tokens")
    w5 += max(0, num(u, "cache_creation_input_tokens") - w5 - w1)   # no split recorded: the cheaper rate
    return num(u, "input_tokens"), w5, w1, num(u, "cache_read_input_tokens"), num(u, "output_tokens")


def rates(model, u):
    """The request's five prices, or None when the model (or its fast price) is not in the table."""
    key = model_key(model)
    price = PRICES.get(key)
    if not price:
        return None
    t = counters(u)
    if key in LONG and sum(t[:4]) > LONG[key][0]:
        price = LONG[key][1]
    if u.get("speed") == "fast":
        if key not in FAST:
            return None
        base_in, base_out = FAST[key]
        price = tuple(p * base_in / price[0] for p in price[:4]) + (base_out,)
    return tuple(p * US_ONLY for p in price) if u.get("inference_geo") == "us" else price


def read_cost(model, u):
    return counters(u)[3] * rates(model, u)[3] / 1e6


def cost(model, u):
    """USD at list price, or None when unpriced."""
    price = rates(model, u)
    if not price:
        return None
    total = sum(n * p for n, p in zip(counters(u), price)) / 1e6
    tools = u.get("server_tool_use") if isinstance(u.get("server_tool_use"), dict) else {}
    return total + SEARCH * num(tools, "web_search_requests")


def read(path, since, seen):
    """(session name, first folder, {request id: (model, usage)}) of one transcript."""
    name, cwd, requests = "", "", {}
    try:
        f = open(path, encoding="utf-8", errors="replace")
    except OSError:
        return name, cwd, requests
    with f:
        for line in f:
            if not ('"usage"' in line or '"agentName"' in line or (not cwd and '"cwd"' in line)):
                continue
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if not isinstance(d, dict):
                continue
            if d.get("type") == "agent-name":
                name = d.get("agentName") or name
            cwd = cwd or d.get("cwd") or ""
            m = d.get("message")
            if d.get("type") != "assistant" or not isinstance(m, dict) or not isinstance(m.get("usage"), dict):
                continue
            if since and str(d.get("timestamp", ""))[:10] < since:
                continue
            # one request is written as several lines, and a resumed session copies earlier ones: count each once
            rid = m.get("id") or d.get("requestId") or d.get("uuid")
            if rid in seen and rid not in requests:
                continue
            seen.add(rid)
            old = requests.get(rid)
            if not old or num(m["usage"], "output_tokens") >= num(old[1], "output_tokens"):
                requests[rid] = (m.get("model", ""), m["usage"])
    return name, cwd, requests


def collect(since, root):
    config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    base = os.path.join(glob.escape(config), "projects", "*")
    rows, unpriced, seen, mine = {}, {}, set(), canon(root)
    for path in sorted(glob.glob(os.path.join(base, "*.jsonl")), key=os.path.getmtime):
        sid = path[:-len(".jsonl")]
        name, cwd, requests = read(path, since, seen)
        task = TASK.search(name)
        if task:
            role = task.group(1)
        elif cwd and canon(cwd) == mine:
            role = "orchestrator"
        else:
            continue
        subs = {}
        for sub in glob.glob(os.path.join(glob.escape(sid), "subagents", "**", "*.jsonl"), recursive=True):
            subs.update(read(sub, since, seen)[2])
        for label, found in ((role, requests), (role + " subagents", subs)):
            for model, u in found.values():
                t = counters(u)
                if not any(t):
                    continue
                r = rows.setdefault(label, {"sessions": set(), "requests": 0, "tokens": [0] * 5, "cost": 0.0, "read": 0.0})
                r["sessions"].add(sid)
                r["requests"] += 1
                r["tokens"] = [a + b for a, b in zip(r["tokens"], t)]
                c = cost(model, u)
                if c is None:
                    k = model_key(model) or "unknown"
                    if u.get("speed") == "fast" and k in PRICES:
                        k += " (fast)"
                    unpriced[k] = unpriced.get(k, 0) + sum(t)
                    continue
                r["cost"] += c
                r["read"] += read_cost(model, u)
    return rows, unpriced


def short(n):
    return f"{n / 1e6:.1f}M" if n >= 1e6 else f"{n / 1e3:.1f}k" if n >= 1e3 else str(int(n))


def main(argv):
    since = ""
    if argv:
        try:
            if len(argv) != 2 or argv[0] != "--since":
                raise ValueError
            since = datetime.date.fromisoformat(argv[1]).isoformat()
        except ValueError:
            raise SystemExit("usage: unigent report --tokens [--since YYYY-MM-DD]")
    rows, unpriced = collect(since, home())
    print(f"Token cost{' since ' + since if since else ''} at list prices ({PRICE_SOURCE}, {PRICE_DATE}); not your bill.")
    if not rows:
        print("No unigent session with usage counters found.")
        return
    line = "{:<24} {:>8} {:>8} {:>8} {:>11} {:>10} {:>8} {:>10}"
    print(line.format("Role", "Sessions", "Requests", "Input", "Cache write", "Cache read", "Output", "Cost"))
    order = ["orchestrator", "L0", "L1", "L2", "L3"]
    for label in [x for o in order for x in (o, o + " subagents") if x in rows]:
        r = rows[label]
        i, w5, w1, cr, out = r["tokens"]
        print(line.format(label, len(r["sessions"]), r["requests"], short(i), short(w5 + w1), short(cr), short(out),
                          f"${r['cost']:.2f}"))
    total = sum(r["cost"] for r in rows.values())
    reads = sum(r["read"] for r in rows.values())
    print(f"Total ${total:.2f}" + (f", of which re-reading cached context ${reads:.2f} ({reads / total:.0%})" if total else ""))
    if unpriced:
        print("Unpriced (model not in the price table, not in the costs above): "
              + ", ".join(f"{k} {short(v)} tokens" for k, v in sorted(unpriced.items())))


if __name__ == "__main__":
    main(sys.argv[1:])
