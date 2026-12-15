#!/usr/bin/env python3
"""Usage guard: the owner's real 5-hour and weekly Claude limits, and the usage mode they imply.

Claude Code passes `rate_limits.five_hour` and `rate_limits.seven_day` ({used_percentage, resets_at}) to
the status line command (Pro, Max and similar plans, after the first reply of a session). `tap` is that
status line: it saves a snapshot to ~/.config/unigent/usage.json, then prints the owner's previous status
line (kept in ~/.config/unigent/statusline-next.json) or a short unigent one.

  usage.py                  print usage and the implied mode
  usage.py --mode           print only the implied mode: green, amber, red or unknown
  usage.py --json           machine-readable
  usage.py --record <task-id> <event>   append the current percentages to <home>/usage-log.csv, if known
  usage.py tap              (status line command; reads Claude Code's JSON on stdin)
  usage.py --install        make the status line the tap, keeping the current one behind it
  usage.py --uninstall      restore the previous status line

Thresholds (either window): 95% and up -> red (queue new work), 80% and up -> amber (L0-L1, one at a time).
A snapshot older than 6 hours, or a window past its reset time, counts as unknown for that window.
"""
import json
import os
import shlex
import subprocess
import sys
import time

CFG = os.path.join(os.path.expanduser("~"), ".config", "unigent")
SNAP = os.path.join(CFG, "usage.json")
NEXT = os.path.join(CFG, "statusline-next.json")
SETTINGS = os.path.join(os.path.expanduser("~"), ".claude", "settings.json")
RED, AMBER, STALE = 95.0, 80.0, 6 * 3600


def load(p, default=None):
    try:
        with open(p, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save(p, data):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    tmp = f"{p}.{os.getpid()}.tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f)
    os.replace(tmp, p)


def windows(now=None):
    now = now or time.time()
    s = load(SNAP, {}) or {}
    if now - s.get("updated_at", 0) > STALE:
        return {}, s.get("updated_at")
    out = {}
    for k in ("five_hour", "seven_day"):
        w = s.get(k) or {}
        pct, reset = w.get("used_percentage"), w.get("resets_at")
        if isinstance(pct, (int, float)) and (not reset or reset > now):
            out[k] = {"used_percentage": float(pct), "resets_at": reset}
    return out, s.get("updated_at")


def implied_mode(ws):
    if not ws:
        return "unknown"
    top = max(w["used_percentage"] for w in ws.values())
    return "red" if top >= RED else "amber" if top >= AMBER else "green"


def fmt_reset(ts):
    if not ts:
        return "?"
    mins = max(0, int((ts - time.time()) // 60))
    return f"{mins // 60}h{mins % 60:02d}m" if mins < 48 * 60 else f"{mins // 1440}d"


def is_ours(cmd):
    return any(x in (cmd or "") for x in ("usage-tap.sh", "usage.py"))


def tap():
    raw = sys.stdin.read()
    try:
        data = json.loads(raw or "{}")
    except ValueError:
        data = {}
    rl = data.get("rate_limits") or {}
    if rl.get("five_hour") or rl.get("seven_day"):
        save(SNAP, {"five_hour": rl.get("five_hour"), "seven_day": rl.get("seven_day"), "updated_at": int(time.time())})
    nxt = load(NEXT)
    if nxt and nxt.get("command") and not is_ours(nxt["command"]):
        try:
            r = subprocess.run(nxt["command"], input=raw, shell=True, capture_output=True, text=True, timeout=10)
            sys.stdout.write(r.stdout)
            return
        except Exception:
            pass
    ws, _ = windows()
    parts = [(data.get("model") or {}).get("display_name") or "claude"]
    if "five_hour" in ws:
        parts.append(f"5h {ws['five_hour']['used_percentage']:.0f}%")
    if "seven_day" in ws:
        parts.append(f"wk {ws['seven_day']['used_percentage']:.0f}%")
    print(" · ".join(parts))


def install(undo=False):
    d = load(SETTINGS, {}) or {}
    me = os.path.realpath(__file__)
    ours = is_ours((d.get("statusLine") or {}).get("command", ""))
    if undo:
        prev = load(NEXT)
        if ours:
            if prev and prev.get("command") and not is_ours(prev["command"]):
                d["statusLine"] = prev
            else:
                d.pop("statusLine", None)
        if os.path.exists(NEXT):
            os.remove(NEXT)
        print("status line restored")
    else:
        if not ours:
            if d.get("statusLine") and not is_ours(d["statusLine"].get("command", "")):
                save(NEXT, d["statusLine"])
            d["statusLine"] = {"type": "command", "command": f'bash "{os.path.join(os.path.dirname(me), "hooks", "usage-tap.sh")}"'}
            print("status line now records usage for unigent" + (" (your previous one still shows)" if os.path.exists(NEXT) else ""))
        else:
            print("already installed")
    if os.path.exists(SETTINGS):
        import shutil
        shutil.copy(SETTINGS, SETTINGS + ".bak-unigent-" + time.strftime("%Y%m%d%H%M%S"))
    os.makedirs(os.path.dirname(SETTINGS), exist_ok=True)
    tmp = SETTINGS + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2)
        f.write("\n")
    os.replace(tmp, SETTINGS)


def record(root, task, event):
    """One line per dispatch and finish: time, task, event, 5-hour %, weekly %. Nothing when usage is unknown."""
    ws, _ = windows()
    if not ws:
        return
    pct = [f"{ws[k]['used_percentage']:.0f}" if k in ws else "" for k in ("five_hour", "seven_day")]
    with open(os.path.join(root, "usage-log.csv"), "a", encoding="utf-8", newline="\n") as f:
        f.write(",".join([time.strftime("%Y-%m-%d %H:%M"), task, event] + pct) + "\n")


def main(argv):
    if argv[:1] == ["--record"] and len(argv) == 3:
        sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
        from paths import home
        return record(home(), argv[1], argv[2])
    if argv[:1] == ["tap"]:
        return tap()
    if "--install" in argv:
        return install()
    if "--uninstall" in argv:
        return install(undo=True)
    ws, updated = windows()
    mode = implied_mode(ws)
    if "--mode" in argv:
        print(mode)
        return
    if "--json" in argv:
        print(json.dumps({"windows": ws, "updated_at": updated, "implied_mode": mode}))
        return
    if not ws:
        print("usage: unknown (no fresh snapshot; `unigent usage --install` records it from the status line)")
        return
    bits = [f"{'5-hour' if k == 'five_hour' else 'weekly'} {w['used_percentage']:.0f}% (resets in {fmt_reset(w['resets_at'])})"
            for k, w in ws.items()]
    print(f"usage: {', '.join(bits)} -> {mode}")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Exception as e:
        if sys.argv[1:2] == ["tap"]:
            print("claude")
        else:
            raise SystemExit(f"unigent usage: {e}")
