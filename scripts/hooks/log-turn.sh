#!/usr/bin/env bash
# unigent hook wrapper; see hook.py. Never fails the session.
. "$(dirname "$0")/../py.sh"
pyx -I "$(dirname "$0")/hook.py" log-turn || true
