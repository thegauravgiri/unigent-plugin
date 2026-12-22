#!/usr/bin/env bash
# dev-mode.sh on|off|status
# Switches which copy of the unigent plugin Claude Code runs:
#   on      this local checkout, including unpushed edits (to test a change before publishing it). When the registered
#           project for this repository has a shared working branch (reg Work), that branch's worktree instead.
#   off     the published version on GitHub (normal use)
#   status  which one is active: folder, branch and commit
# Copies the switched rules into the unigent home at once. Run it when no task is working;
# restart the orchestrator session afterwards so it loads the switched plugin.
set -euo pipefail
export UNIGENT_SETUP=1
source "$(dirname "$0")/lib.sh"
GITHUB=thegauravgiri/unigent-plugin
CHECKOUT="$CODE"   # this script's own repo; run it from the local checkout for "on"

WHEN="changes show after a restart of the session, or /reload-plugins in it; scripts run through \`unigent\` use the new files at once (CLAUDE_CODE_PLUGIN_DIR_WATCH does not reload a marketplace install)"

current() {
  pyx -I -c 'import json,os
d=json.load(open(os.path.expanduser("~/.claude/settings.json")))
s=d.get("extraKnownMarketplaces",{}).get("unigent",{}).get("source",{})
print(s.get("path") or s.get("repo") or s.get("url") or "none")'
}

# shared_checkout: when a registered project of this checkout's repository has a shared working branch, prints that
# branch's worktree (creating it from the base branch when there is none yet). Prints nothing otherwise.
git_common() { (cd "$1" 2>/dev/null && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P); }
shared_checkout() {
  local mine name path work base start wt
  [ -f "$UNIGENT/registry.md" ] || return 0
  mine=$(git_common "$CHECKOUT") || return 0
  while IFS=$'\t' read -r name path _; do
    work=$(work_branch "$name"); [ -n "$work" ] || continue
    [ "$(git_common "$path" || true)" = "$mine" ] || continue
    wt=$(shared_worktree "$path" "$work") || return 1
    if [ ! -d "$wt" ]; then
      base=$(base_branch "$name" "$path"); start=$(base_ref "$path" "$base")
      [ -n "$start" ] || git -C "$path" show-ref --verify --quiet "refs/heads/$work" || die "cannot create $work: no base branch $base"
    fi
    make_shared_worktree "$path" "$work" "${start:-}" "$wt" || die "could not create the worktree $wt"
    echo "$wt"
    return 0
  done < <(reg list)
}

switch() {   # <marketplace source>
  if [ -n "$(task_sessions | awk -F'\t' '$2 == "working"')" ]; then die "a task session is working; switch when none is"; fi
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
    SHARED=$(shared_checkout) || exit 1
    if [ -n "$SHARED" ]; then
      [ -f "$SHARED/.claude-plugin/marketplace.json" ] || die "the shared branch worktree $SHARED holds no plugin (.claude-plugin/marketplace.json)"
      CHECKOUT=$SHARED
    fi
    mkdir -p "$HOME/.config/unigent" && echo "$CHECKOUT" > "$HOME/.config/unigent/dev"
    switch "$CHECKOUT"
    echo "dev mode: running $CHECKOUT (branch $(git -C "$CHECKOUT" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "?"))"
    echo "$WHEN" ;;
  off)
    rm -f "$HOME/.config/unigent/dev"
    switch "$GITHUB" ;;
  status)
    SRC=$(current)
    echo "unigent plugin from: $SRC"
    if [ -d "$SRC" ]; then
      echo "dev mode: on"
      echo "folder: $SRC"
      if git -C "$SRC" rev-parse --git-dir >/dev/null 2>&1; then
        echo "branch: $(git -C "$SRC" rev-parse --abbrev-ref HEAD)"
        echo "commit: $(git -C "$SRC" log -1 --format='%h %s')$([ -z "$(git -C "$SRC" status --porcelain 2>/dev/null)" ] || echo ' (plus uncommitted edits)')"
      fi
      echo "$WHEN"
    else   # the published copy: what Claude Code recorded when it installed it
      echo "dev mode: off (the published version)"
      pyx -I -c 'import json,os
try:
    e=json.load(open(os.path.expanduser("~/.claude/plugins/installed_plugins.json")))["plugins"]["unigent@unigent"][0]
except Exception:
    raise SystemExit
print("folder: %s" % e.get("installPath","?"))
print("version: %s, commit: %s" % (e.get("version","?"), (e.get("gitCommitSha") or "?")[:7]))'
    fi
    echo "rules and scripts from: $(cat "$HOME/.config/unigent/code" 2>/dev/null || echo unknown)" ;;
  *) die "usage: dev-mode.sh on|off|status" ;;
esac
