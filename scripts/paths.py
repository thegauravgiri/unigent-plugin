#!/usr/bin/env python3
"""Where unigent's code and the owner's private home live (shared by the Python scripts)."""
import os

CODE = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))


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
