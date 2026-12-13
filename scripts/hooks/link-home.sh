#!/usr/bin/env bash
# SessionStart: keep the owner's home pointing at the installed plugin version. The home's scripts/ and
# templates/ are symlinks into the plugin, so a plugin update reaches the orchestrator with no copying.
# Does nothing until /unigent:setup has made a home. Never fails the session.
CODE="$(cd -P "$(dirname "$0")/.." && cd .. && pwd)"
H="${UNIGENT_HOME:-$(cat "$HOME/.config/unigent/home" 2>/dev/null || true)}"
[ -n "$H" ] && [ -f "$H/registry.md" ] || exit 0
# dev mode (scripts/dev-mode.sh on): link to the local checkout instead of the installed copy
DEV=$(cat "$HOME/.config/unigent/dev" 2>/dev/null || true)
if [ -n "$DEV" ] && [ -d "$DEV/scripts" ]; then CODE=$DEV; fi
for d in scripts templates; do
  if [ -L "$H/$d" ] || [ ! -e "$H/$d" ]; then
    [ "$(readlink "$H/$d" 2>/dev/null)" = "$CODE/$d" ] || ln -sfn "$CODE/$d" "$H/$d"
  fi
done
exit 0
