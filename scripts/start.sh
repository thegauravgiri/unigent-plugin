#!/usr/bin/env bash
# start.sh [--new] — open the orchestrator: the one interactive Claude Code session in the unigent home.
# Continues the most recent session there (so /resume, VS Code and `claude --resume unigent` find the same
# conversation), or starts one named "unigent". --new starts a fresh one.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
cd "$UNIGENT"
NATIVE=$(pwd -P); if command -v cygpath >/dev/null 2>&1; then NATIVE=$(cygpath -w "$NATIVE"); fi
PROJ_DIR="$HOME/.claude/projects/$(printf '%s' "$NATIVE" | sed 's#[^A-Za-z0-9]#-#g')"
if [ "${1:-}" != --new ] && ls "$PROJ_DIR"/*.jsonl >/dev/null 2>&1; then
  exec claude --continue
fi
exec claude --name unigent "Start of an orchestrator session: run unigent status and give me the overview."
