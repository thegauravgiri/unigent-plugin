#!/usr/bin/env bash
# dev-mode.sh on|off|status
# Switches which copy of the unigent plugin Claude Code runs:
#   on      this local checkout, including unpushed edits (to test a change before publishing it)
#   off     the published version on GitHub (normal use)
#   status  which one is active
# Copies the switched rules into the unigent home at once. Run it when no task is working;
# restart the orchestrator session afterwards so it loads the switched plugin.
set -euo pipefail
export UNIGENT_SETUP=1
source "$(dirname "$0")/lib.sh"
GITHUB=thegauravgiri/unigent-plugin
CHECKOUT="$CODE"   # this script's own repo; run it from the local checkout for "on"

current() {
  pyx -I -c 'import json,os
d=json.load(open(os.path.expanduser("~/.claude/settings.json")))
s=d.get("extraKnownMarketplaces",{}).get("unigent",{}).get("source",{})
print(s.get("path") or s.get("repo") or s.get("url") or "none")'
}

switch() {   # <marketplace source>
  if [ -n "$(running_sessions | awk -F'\t' '$2 == "working"')" ]; then die "a task session is working; switch when none is"; fi
  claude plugin uninstall unigent@unigent >/dev/null 2>&1 || true
  claude plugin marketplace remove unigent >/dev/null 2>&1 || true
  claude plugin marketplace add "$1" >/dev/null
  claude plugin install unigent@unigent >/dev/null
  local root="$1"
  if [ ! -d "$1/.claude-plugin" ]; then   # published: run the installed copy's sync, not this checkout's
    root=$(pyx -I -c 'import glob,os;v=glob.glob(os.path.expanduser("~/.claude/plugins/cache/unigent/unigent/*/"));print(max(v,key=lambda p:[int(x) if x.isdigit() else 0 for x in os.path.basename(p.rstrip("/")).split(".")]).rstrip("/"))')
  fi
  pyx -I "$root/scripts/sync_home.py"   # copies the switched copy's rules into the home
  echo "unigent plugin now from: $(current)   (rules from $(cat "$HOME/.config/unigent/code" 2>/dev/null))"
  echo "restart the orchestrator session (./start in the home folder) to load it"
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
    echo "rules and scripts from: $(cat "$HOME/.config/unigent/code" 2>/dev/null || echo unknown)" ;;
  *) die "usage: dev-mode.sh on|off|status" ;;
esac
