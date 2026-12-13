#!/usr/bin/env bash
# Status line command: records usage for unigent, then shows the previous status line. Never fails.
. "$(dirname "$0")/../py.sh"
pyx -I "$(dirname "$0")/../usage.py" tap || echo claude
