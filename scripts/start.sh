#!/usr/bin/env bash
# start.sh [--new] — open the orchestrator: the one interactive Claude Code session in the unigent home.
# Continues the most recent session there (so /resume, VS Code and `claude --resume unigent` find the same
# conversation), or starts one named "unigent". --new starts a fresh one. If that conversation is running as a
# background session, `claude --continue` only prints a hint and exits, so attach to it instead.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
cd "$UNIGENT"
NATIVE=$(pwd -P); if command -v cygpath >/dev/null 2>&1; then NATIVE=$(cygpath -w "$NATIVE"); fi
PROJ_DIR="$HOME/.claude/projects/$(printf '%s' "$NATIVE" | sed 's#[^A-Za-z0-9]#-#g')"
if [ "${1:-}" != --new ] && ls "$PROJ_DIR"/*.jsonl >/dev/null 2>&1; then
  # No --all: that also lists finished sessions, and attaching to one would reopen an old conversation.
  # Only a background session whose cwd is the home itself counts; task sessions live in projects or worktrees.
  # Any failure here (old CLI, bad JSON) just means "no match" and falls through to --continue.
  BG=$({ claude agents --json 2>/dev/null || true; } | pyx -I -c '
import json, os, sys
def norm(p):
    return os.path.normcase(os.path.realpath(p))
try:
    rows = [r for r in json.load(sys.stdin) if isinstance(r, dict) and r.get("kind") == "background"
            and r.get("cwd") and norm(str(r["cwd"])) == norm(sys.argv[1]) and (r.get("id") or r.get("sessionId"))]
    rows.sort(key=lambda r: str(r.get("startedAt") or ""))
    if rows: print(rows[-1].get("id") or rows[-1]["sessionId"])
except Exception:
    pass' "$NATIVE" 2>/dev/null || true)
  if [ -n "$BG" ]; then exec claude attach "$BG"; fi
  exec claude --continue
fi
exec claude --name unigent "Start of an orchestrator session: run unigent status and give me the overview."
