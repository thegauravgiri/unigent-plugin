#!/usr/bin/env python3
"""The owner's personal preferences, in <home>/prefs.md (stdlib only). The plugin ships none.

  prefs.py [show]                                  the file's preferences
  prefs.py set <key> <scope>=<name> <value>        add or replace one
  prefs.py unset <key> <scope>=<name>              remove one
  prefs.py path                                    where the file is
  prefs.py match <cli> <project> <group> <url>...  (push, pr) "<account><TAB><scope>=<name>", or nothing

One preference per line: `<key> <scope>=<name>: <value>`; lines starting with # are comments.
Keys: gh-account, glab-account, az-account. Scopes, the most specific wins: project, group, owner (the owner
of the remote repository: the GitHub user or organisation, GitLab top group or Azure DevOps organisation).
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "hooks"))
import reg  # noqa: E402
from hook import scrub  # noqa: E402
from pr import split_url  # noqa: E402

KEYS = ("gh-account", "glab-account", "az-account")
SCOPES = ("project", "group", "owner")  # most specific first
NAME = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]*$")
ACCOUNT = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._@+#\\-]*$")
LINE = re.compile(r"^(\S+)\s+(\w+)=(\S+?):\s+(\S+)$")
HEADER = ("# unigent preferences: yours alone, the plugin ships none. One per line:\n"
          "#   <key> <scope>=<name>: <value>     keys: gh-account, glab-account, az-account\n"
          "#   scopes: project, group, owner (of the remote repository); the most specific wins\n")


def path():
    return os.path.join(reg.ROOT, "prefs.md")


def read_lines():
    try:
        with open(path(), encoding="utf-8-sig") as f:
            return f.read().splitlines()
    except FileNotFoundError:
        return []
    except (OSError, UnicodeError) as e:
        sys.exit(f"unigent: cannot read {path()}: {e}")


def parse(line):
    """(key, scope, name, value) of a preference line; None for a comment or another kind of line. A line that
    looks like an account preference but does not parse stops: skipping it could push under the wrong account."""
    s = re.sub(r"^[-*]\s+", "", line.strip())
    if not re.match(r"(gh|glab|az)[-_ ]?account\b", s, re.I):
        return None
    m = LINE.match(s)
    if not m or m.group(1) not in KEYS or m.group(2) not in SCOPES or not ACCOUNT.match(m.group(4)):
        sys.exit(f"unigent: cannot understand this line in {path()}: {scrub(s)}\n"
                 "unigent: write it as: gh-account owner=<owner>: <account>   (or project=, group=)")
    return m.group(1), m.group(2), m.group(3), m.group(4)


def entries():
    return [e for e in map(parse, read_lines()) if e]


def remote_owner(url):
    host, repo = split_url(url)
    if len(host) < 2:  # a local path, or a Windows drive letter
        return ""
    parts = repo.split("/")
    if host.endswith(".visualstudio.com") and host != "vs-ssh.visualstudio.com":
        return host.split(".")[0]
    if parts[0] == "v3" and len(parts) > 1:  # Azure DevOps over SSH: v3/<org>/<project>/<repo>
        return parts[1]
    return parts[0]


def match(cli, project, group, urls):
    owners = {remote_owner(u).lower() for u in urls} - {""}
    found = entries()
    for scope in SCOPES:
        want = {"project": {project.lower()}, "group": {group.lower()} - {"-", ""}, "owner": owners}[scope]
        hits = [e for e in found if e[0] == f"{cli}-account" and e[1] == scope and e[2].lower() in want]
        if hits:
            if len(want) > 1 and len({e[3] for e in hits}) > 1:
                sys.exit("unigent: the remote's fetch and push owners have different accounts in prefs; "
                         f"set one for the project: unigent prefs set {cli}-account project={project} <account>")
            return f"{hits[-1][3]}\t{scope}={hits[-1][2]}"
    return ""


def target(key, spec):
    scope, _, name = spec.partition("=")
    if key not in KEYS:
        sys.exit(f"unigent: unknown preference '{key}' (known: {', '.join(KEYS)})")
    if scope not in SCOPES or not NAME.match(name):
        sys.exit("unigent: say what it applies to: project=<name>, group=<name> or owner=<remote owner>")
    return scope, name


def save(lines):
    os.makedirs(reg.ROOT, exist_ok=True)
    tmp = path() + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines).rstrip("\n") + "\n")
    os.replace(tmp, path())


def without(lines, key, scope, name):
    def same(line):
        e = parse(line)
        return bool(e) and e[:2] == (key, scope) and e[2].lower() == name.lower()
    return [x for x in lines if not same(x)]


def main(a):
    cmd = a[0] if a else "show"
    if not os.path.isfile(os.path.join(reg.ROOT, "registry.md")):
        sys.exit("unigent: no home folder set up yet; run /unigent:setup")
    if cmd == "show" and len(a) <= 1:
        found = entries()
        for key, scope, name, value in found:
            print(f"{key} {scope}={name}: {value}")
        if not found:
            print("no preferences set (unigent prefs set gh-account owner=<owner> <account>)")
    elif cmd == "path":
        print(path())
    elif cmd == "set" and len(a) == 4:
        key, value = a[1], a[3]
        scope, name = target(key, a[2])
        if scrub(value) != value or scrub(name) != name:
            sys.exit("unigent: that looks like a credential; preferences hold account names, never tokens")
        if not ACCOUNT.match(value):
            sys.exit("unigent: not an account name")
        if scope == "project" and name not in [r["Project"] for r in reg.load()[3]]:
            sys.exit(f"unigent: unknown project: {name}")
        lines = read_lines() or HEADER.splitlines()
        save(without(lines, key, scope, name) + [f"{key} {scope}={name}: {value}"])
        print(f"set {key} {scope}={name}: {value}")
    elif cmd == "unset" and len(a) == 3:
        scope, name = target(a[1], a[2])
        lines = read_lines()
        kept = without(lines, a[1], scope, name)
        if len(kept) == len(lines):
            sys.exit(f"unigent: {a[1]} {a[2]} is not set")
        save(kept)
        print(f"removed {a[1]} {scope}={name}")
    elif cmd == "match" and len(a) >= 5:
        r = match(a[1], a[2], a[3], a[4:])
        if r:
            print(r)
    else:
        sys.exit("usage: unigent prefs [show | set <key> <scope>=<name> <value> | unset <key> <scope>=<name> | path]")


if __name__ == "__main__":
    main(sys.argv[1:])
