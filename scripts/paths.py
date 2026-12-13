#!/usr/bin/env python3
"""Where unigent's code and the owner's private home live (shared by the Python scripts)."""
import os

CODE = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))


def canon(p):
    """Comparable form of a path on any OS: resolved, and case-folded where the file system is (Windows).
    Also accepts Git Bash style /c/Users/... on Windows."""
    if os.name == "nt" and len(p) > 2 and p[0] == "/" and p[2] == "/" and p[1].isalpha():
        p = p[1] + ":" + p[2:]
    return os.path.normcase(os.path.realpath(p))


def inside(child, parent):
    c, p = canon(child), canon(parent)
    return c == p or c.startswith(p.rstrip(os.sep) + os.sep)


def home():
    h = os.environ.get("UNIGENT_HOME")
    if not h:
        try:
            h = open(os.path.expanduser("~/.config/unigent/home")).read().strip()
        except OSError:
            h = ""
    if not h or not os.path.isfile(os.path.join(h, "registry.md")):
        raise SystemExit("unigent: no home folder set up yet; run /unigent:setup")
    return h
