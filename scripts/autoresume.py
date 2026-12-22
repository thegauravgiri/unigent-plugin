#!/usr/bin/env python3
"""Auto-resume helpers: tell a transient API/network failure from a real end of turn, read the settings, count tries.

  autoresume.py transient         stdin is a turn's last message; exit 0 when it is a transient error
  autoresume.py kind              stdin is such a message; print a short label for the ledger
  autoresume.py scan <transcript> exit 0 when the transcript's last assistant turn is a transient error
  autoresume.py failed <transcript> exit 0 when it ended on any API error, transient or not
  autoresume.py enabled           exit 0 unless the home's `auto-resume` file says off (default on)
  autoresume.py delays            the backoff in minutes, one per line; its length is the attempt limit
  autoresume.py attempts <task>   attempts already recorded in the ledger for the task
  autoresume.py gaveup <task>     exit 0 when the ledger already says it gave up on the task
  autoresume.py age <task>        minutes since the task's latest start row (dispatched, replied, followup, auto-resume)

Settings live in the owner's home: `auto-resume` holds on or off (default on); `auto-resume-delays` holds the
backoff in minutes (default "1 3 10", so at most 3 attempts per task; at most 5 entries are read).
Also imported by hooks/hook.py. Run with `python3 -I`; stdlib only.
"""
import datetime
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from paths import home  # noqa: E402

DEFAULT_DELAYS = [1, 3, 10]
MAX_ATTEMPTS = 5
# Short messages only: a long answer that merely mentions a network problem is a real turn, not a failed one.
MAX_LEN = 800
# The one list of what counts as transient. TRANSIENT matches anywhere in a short message.
TRANSIENT = (
    r"\b(?:ENOTFOUND|ECONNRESET|ECONNREFUSED|ECONNABORTED|ETIMEDOUT|EAI_AGAIN|EPIPE)\b",
    r"socket hang up|fetch failed|stopped arriving",
    r"connection (?:was )?(?:reset|closed|error|lost|terminated)|network (?:error|connection)",
    r"unable to connect|could not connect|request timed out|timed out waiting",
    r"overloaded_error|(?:api|server|servers|service) (?:is |are )?overloaded|overloaded\W*$",
    r"service unavailable|bad gateway|gateway time-?out|internal server error",
    r"api error\W{0,3}\s*(?:5\d\d|429)\b|\b(?:status|error|http)\W{0,3}(?:500|502|503|504|529)\b",
)
# A response cut off on the way (computer asleep, connection gone). Ordinary words, so they count only in a
# message that Claude Code itself wrote, one that starts "API Error".
CUT_OFF = (r"went to sleep", r"mid-response", r"response above may be incomplete", r"no response from api")
_TRANSIENT = re.compile("|".join(TRANSIENT), re.I)
_CUT_OFF = re.compile("|".join(CUT_OFF), re.I)


def _match(text):
    text = (text or "").strip()
    cut = _CUT_OFF.search(text) if text.lower().startswith("api error") else None
    return cut or _TRANSIENT.search(text)


def is_transient(text):
    text = (text or "").strip()
    return bool(text) and len(text) <= MAX_LEN and bool(_match(text))


def kind(text):
    m = _match(text)
    return re.sub(r"\s+", " ", m.group(0)).strip()[:40] if m else "network error"


def _read(name):
    try:
        with open(os.path.join(home(), name), encoding="utf-8") as f:
            return f.read().strip().lower()
    except OSError:
        return ""


def enabled():
    return _read("auto-resume") not in ("off", "no", "false", "0", "disabled")


def delays():
    out = []
    for tok in re.split(r"[\s,]+", _read("auto-resume-delays")):
        if tok.isdigit() and int(tok) <= 120:
            out.append(int(tok))
    return (out or DEFAULT_DELAYS)[:MAX_ATTEMPTS]


def _ledger(task):
    """Ledger rows of one task as (datetime, event, outcome)."""
    rows = []
    try:
        with open(os.path.join(home(), "ledger.md"), encoding="utf-8", errors="replace") as f:
            for line in f:
                c = [x.strip() for x in line.strip().strip("|").split("|")]
                if len(c) >= 8 and c[2] == task:
                    try:
                        when = datetime.datetime.strptime(f"{c[0]} {c[1]}", "%Y-%m-%d %H:%M")
                    except ValueError:
                        continue
                    rows.append((when, c[6], c[7]))
    except OSError:
        pass
    return rows


def attempts(task):
    return sum(1 for _, e, _ in _ledger(task) if e in ("auto-resume", "auto-resume-failed"))


def gave_up(task):
    return any(e == "auto-resume-gave-up" for _, e, _ in _ledger(task))


def age_minutes(task):
    starts = [w for w, e, _ in _ledger(task) if e in ("dispatched", "replied", "followup", "auto-resume")]
    return int((datetime.datetime.now() - max(starts)).total_seconds() // 60) if starts else 0


def _last_turn(path, tail=65536):
    """(text, is an API error) of the last assistant entry of a transcript (JSON lines)."""
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            f.seek(max(0, f.tell() - tail))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return "", False
    for line in reversed(lines):
        try:
            e = json.loads(line)
        except ValueError:
            continue
        if not isinstance(e, dict) or e.get("type") != "assistant":
            continue
        c = (e.get("message") or {}).get("content")
        if isinstance(c, list):
            c = " ".join(b.get("text", "") for b in c if isinstance(b, dict))
        return (c if isinstance(c, str) else ""), bool(e.get("isApiErrorMessage"))
    return "", False


def last_turn_text(path):
    return _last_turn(path)[0]


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    if cmd == "transient":
        return 0 if is_transient(sys.stdin.read()) else 1
    if cmd == "scan":
        return 0 if len(argv) > 2 and is_transient(last_turn_text(argv[2])) else 1
    if cmd == "failed":
        text, error = _last_turn(argv[2]) if len(argv) > 2 else ("", False)
        return 0 if error or is_transient(text) else 1
    if cmd == "enabled":
        return 0 if enabled() else 1
    if cmd == "delays":
        print("\n".join(str(d) for d in delays()))
        return 0
    if cmd == "kind":
        print(kind(sys.stdin.read()))
        return 0
    if cmd in ("attempts", "gaveup", "age") and len(argv) > 2:
        if cmd == "attempts":
            print(attempts(argv[2]))
        elif cmd == "age":
            print(age_minutes(argv[2]))
        else:
            return 0 if gave_up(argv[2]) else 1
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
