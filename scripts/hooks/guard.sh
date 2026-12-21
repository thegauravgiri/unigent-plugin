#!/usr/bin/env bash
# PreToolUse guard for unigent task sessions (see guard.py). Never fails the call on its own errors.
. "$(dirname "$0")/../py.sh"
pyx -I "$(dirname "$0")/guard.py" "$@" || true
