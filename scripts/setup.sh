#!/usr/bin/env bash
# setup.sh [<home-folder>] [--roots <folder>]
# One-time setup on a machine (safe to run again). Creates or adopts the owner's private unigent home: the
# folder the orchestrator session runs in, holding registry, ledger, briefs, knowledge and history. The code
# stays in the plugin; the home's scripts/ and templates/ are symlinks into it, refreshed at session start.
# Default home: the one already set up, else ~/unigent. Default scan root for projects: ~/Developer if it
# exists, else your home folder's parent of the unigent home.
set -euo pipefail
export UNIGENT_SETUP=1
source "$(dirname "$0")/lib.sh"
H="" ROOTS=""
while [ $# -gt 0 ]; do case "$1" in --roots) ROOTS=$2; shift 2 ;; *) H=$1; shift ;; esac; done
for t in claude git python3; do command -v "$t" >/dev/null || die "$t is not installed"; done
H=${H:-${UNIGENT:-$HOME/unigent}}; H=${H/#\~/$HOME}
mkdir -p "$H" && H=$(cd "$H" && pwd)
case "$H/" in "$CODE"/*) die "keep the home outside the plugin folder" ;; esac
for d in scripts templates; do
  if [ -e "$H/$d" ] && [ ! -L "$H/$d" ]; then die "$H/$d is a real folder (an older unigent layout?). Move it away, then run setup again."; fi
done
mkdir -p "$HOME/.config/unigent" && echo "$H" > "$HOME/.config/unigent/home"

T="$CODE/templates/home"
mkdir -p "$H/.claude" "$H/briefs" "$H/knowledge/patterns" "$H/groups" "$H/projects" "$H/history"
for f in registry.md ledger.md; do [ -f "$H/$f" ] || cp "$T/$f" "$H/$f"; done
[ -f "$H/knowledge/inbox.md" ] || cp "$T/inbox.md" "$H/knowledge/inbox.md"
[ -f "$H/.gitignore" ] || cp "$T/gitignore" "$H/.gitignore"
[ -f "$H/.claude/settings.json" ] || cp "$T/settings.json" "$H/.claude/settings.json"
if [ ! -f "$H/CLAUDE.md" ]; then cp "$T/CLAUDE.md" "$H/CLAUDE.md"
elif ! grep -q '^@templates/orchestrator.md' "$H/CLAUDE.md"; then
  echo "note: $H/CLAUDE.md does not import @templates/orchestrator.md, so it misses plugin rule updates"
fi
[ -f "$H/usage-mode" ] || echo green > "$H/usage-mode"
if [ -n "$ROOTS" ]; then (cd "${ROOTS/#\~/$HOME}" && pwd) > "$H/roots"
elif [ ! -f "$H/roots" ]; then
  if [ -d "$HOME/Developer" ]; then echo "$HOME/Developer" > "$H/roots"; else dirname "$H" > "$H/roots"; fi
fi
for d in scripts templates; do ln -sfn "$CODE/$d" "$H/$d"; done
[ -d "$H/.git" ] || git -C "$H" init -q -b main

# Keep transcripts long enough for the history archive (user-level setting, backed up first).
S="$HOME/.claude/settings.json"; [ -f "$S" ] || echo '{}' > "$S"
python3 -I - "$S" <<'PY'
import json, shutil, sys, time
p = sys.argv[1]; d = json.load(open(p))
if d.get("cleanupPeriodDays", 0) < 90:
    shutil.copy(p, p + ".bak-unigent-" + time.strftime("%Y%m%d%H%M%S"))
    d["cleanupPeriodDays"] = 90
    json.dump(d, open(p, "w"), indent=2)
PY

echo "unigent home: $H (private: keep it out of public remotes; it will hold client names and paths)"
echo "projects are discovered under: $(cat "$H/roots")  (edit $H/roots to change)"
echo "next: open the orchestrator with  $H/scripts/start.sh  and accept the trust prompt for that folder"
