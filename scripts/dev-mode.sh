#!/usr/bin/env bash
# dev-mode.sh on|off|status
# Switches which copy of the unigent plugin Claude Code runs:
#   on      this local checkout, including unpushed edits (to test a change before publishing it)
#   off     the published version on GitHub (normal use)
#   status  which one is active
# Re-points the unigent home's scripts/ and templates/ links at once. Run it when no task is working;
# restart the orchestrator session afterwards so it loads the switched plugin.
set -euo pipefail
export UNIGENT_SETUP=1
source "$(dirname "$0")/lib.sh"
GITHUB=thegauravgiri/unigent-plugin
CHECKOUT="$CODE"   # this script's own repo; run it from the local checkout for "on"

current() {
  python3 -I -c 'import json,os
d=json.load(open(os.path.expanduser("~/.claude/settings.json")))
s=d.get("extraKnownMarketplaces",{}).get("unigent",{}).get("source",{})
print(s.get("path") or s.get("repo") or s.get("url") or "none")'
}

switch() {   # <marketplace source>
  if [ -n "$(running_sessions | awk '$4 == "working"')" ]; then die "a task session is working; switch when none is"; fi
  claude plugin uninstall unigent@unigent >/dev/null 2>&1 || true
  claude plugin marketplace remove unigent >/dev/null 2>&1 || true
  claude plugin marketplace add "$1" >/dev/null
  claude plugin install unigent@unigent >/dev/null
  local root
  if [ -d "$1/.claude-plugin" ]; then
    root="$1"   # a local marketplace is installed from a copy; link the home to the live checkout instead
  else
    root=$(ls -d "$HOME"/.claude/plugins/cache/unigent/unigent/*/ | sort -V | tail -1); root=${root%/}
  fi
  if [ -n "$UNIGENT" ] && [ -f "$UNIGENT/registry.md" ]; then
    for d in scripts templates; do ln -sfn "$root/$d" "$UNIGENT/$d"; done
  fi
  echo "unigent plugin now from: $(current)   (home links -> $root)"
  echo "restart the orchestrator session (scripts/start.sh) to load it"
}

case "${1:-status}" in
  on)
    [ -f "$CHECKOUT/.claude-plugin/marketplace.json" ] || die "run this from the local plugin checkout"
    mkdir -p "$HOME/.config/unigent" && echo "$CHECKOUT" > "$HOME/.config/unigent/dev"
    switch "$CHECKOUT"
    echo "dev mode: edits in $CHECKOUT take effect for new sessions. Hook and command changes need: claude plugin update unigent@unigent" ;;
  off)
    rm -f "$HOME/.config/unigent/dev"
    switch "$GITHUB" ;;
  status)
    echo "unigent plugin from: $(current)"
    [ -z "$UNIGENT" ] || echo "home links -> $(readlink "$UNIGENT/scripts" 2>/dev/null || echo none)" ;;
  *) die "usage: dev-mode.sh on|off|status" ;;
esac
