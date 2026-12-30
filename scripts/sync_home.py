#!/usr/bin/env python3
"""SessionStart: keep the owner's unigent home in step with the installed plugin. Never fails a session.

- Copies the orchestrator rules to <home>/.unigent/orchestrator.md (the home CLAUDE.md imports it), so a
  plugin update reaches the orchestrator with no links: works on Windows as well as macOS and Linux.
- Records the plugin path in ~/.config/unigent/code, which <home>/start uses to open the orchestrator.
- Adds new permission rules from the plugin's home settings template (never removes the owner's own).
- Adds the template's autoCompactWindow when the home has none; a value the owner set is never changed.
- Moves homes from the 0.1 layout: drops the scripts/ and templates/ links into the plugin, and points
  CLAUDE.md at the copied rules.
In dev mode (~/.config/unigent/dev holds a checkout path) the checkout is used instead of the install.
"""
import json
import os
import shutil
import stat
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
CODE = os.path.dirname(HERE)
CFG = os.path.join(os.path.expanduser("~"), ".config", "unigent")

START = """#!/usr/bin/env bash
# Opens the unigent orchestrator session in this folder (written by the unigent plugin; safe to rerun).
code=$(cat "$HOME/.config/unigent/code" 2>/dev/null) || { echo "unigent plugin not found; install it and run /unigent:setup"; exit 1; }
exec bash "$code/scripts/start.sh" "$@"
"""


def read(p):
    try:
        with open(p, encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def write_if_changed(path, text, mode=None):
    if read(path) == text.strip():
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(tmp, path)
    if mode:
        os.chmod(path, os.stat(path).st_mode | mode)


def main():
    home = os.environ.get("UNIGENT_HOME") or read(os.path.join(CFG, "home"))
    if not home or not os.path.isfile(os.path.join(home, "registry.md")):
        return
    code = CODE
    dev = read(os.path.join(CFG, "dev"))
    if dev and os.path.isfile(os.path.join(dev, "templates", "orchestrator.md")):
        code = dev
    write_if_changed(os.path.join(CFG, "code"), code + "\n")
    rules = open(os.path.join(code, "templates", "orchestrator.md"), encoding="utf-8").read()
    write_if_changed(os.path.join(home, ".unigent", "orchestrator.md"), rules)
    try:   # rarely needed procedures the rules point at; inside the home, so reading them needs no permission
        with open(os.path.join(code, "templates", "orchestrator-procedures.md"), encoding="utf-8") as f:
            write_if_changed(os.path.join(home, ".unigent", "procedures.md"), f.read())
    except FileNotFoundError:
        pass
    write_if_changed(os.path.join(home, "start"), START, stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    gi = os.path.join(home, ".gitignore")
    lines = read(gi).splitlines()
    missing = [x for x in (".unigent/", "start", "baselines/") if x not in lines]
    if os.path.isdir(os.path.join(home, ".git")) and missing:
        write_if_changed(gi, "\n".join(lines + missing) + "\n")

    # 0.1 layout: scripts/ and templates/ were links into the plugin cache or a checkout
    for d in ("scripts", "templates"):
        p = os.path.join(home, d)
        if os.path.islink(p):
            os.remove(p)
    cm = os.path.join(home, "CLAUDE.md")
    text = read(cm)
    if "@templates/orchestrator.md" in text:
        write_if_changed(cm, text.replace("@templates/orchestrator.md", "@.unigent/orchestrator.md") + "\n")

    # settings: add the template's permission rules and compact window where the home does not have them yet
    sp = os.path.join(home, ".claude", "settings.json")
    try:
        tpl = json.load(open(os.path.join(code, "templates", "home", "settings.json")))
        cur = json.load(open(sp)) if os.path.isfile(sp) else {}
    except (OSError, ValueError):
        return
    perms = cur.setdefault("permissions", {})
    changed = False
    for key in ("allow", "ask", "deny"):
        have = perms.setdefault(key, [])
        for rule in tpl.get("permissions", {}).get(key, []):
            if rule not in have and not any(rule in perms.get(k, []) for k in ("allow", "ask", "deny")):
                have.append(rule)
                changed = True
    # The orchestrator's cost is mostly re-reading its own context, so it compacts earlier. Only when the key is
    # missing: whatever the owner put there stays.
    if "autoCompactWindow" in tpl and "autoCompactWindow" not in cur:
        cur["autoCompactWindow"] = tpl["autoCompactWindow"]
        changed = True
    if changed:
        write_if_changed(sp, json.dumps(cur, indent=2) + "\n")


if __name__ == "__main__":
    try:
        main()
    except Exception as e:  # a hook must never break a session
        print(f"unigent: home sync skipped ({e})", file=sys.stderr)
    sys.exit(0)
