#!/usr/bin/env python3
"""Where unigent's code and the owner's private home live (shared by the Python scripts)."""
import contextlib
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


@contextlib.contextmanager
def locked(path):
    """Exclusive lock on a lock file, on Unix (fcntl) and Windows (msvcrt)."""
    with open(path, "a+") as f:
        if os.name == "nt":
            import msvcrt
            import time
            f.seek(0)
            for _ in range(600):
                try:
                    msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
                    break
                except OSError:
                    time.sleep(0.05)
            try:
                yield
            finally:
                f.seek(0)
                try:
                    msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
                except OSError:
                    pass
        else:
            import fcntl
            fcntl.flock(f, fcntl.LOCK_EX)
            try:
                yield
            finally:
                fcntl.flock(f, fcntl.LOCK_UN)
