#!/usr/bin/env bash
# unigent hook wrapper; see hook.py
exec python3 -I "$(dirname "$0")/hook.py" log-turn
