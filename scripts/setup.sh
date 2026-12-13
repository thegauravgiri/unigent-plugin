#!/usr/bin/env bash
# setup.sh [<home-folder>] [--roots <folder>]
# One-time setup on a machine (safe to run again). Creates or adopts the owner's private unigent home: the
# folder the orchestrator session runs in, holding registry, ledger, briefs, knowledge and history. The code
# stays in the plugin; a SessionStart hook copies the orchestrator rules into <home>/.unigent/.
# Default home: the one already set up, else ~/unigent. Default scan root for projects: ~/Developer if it
# exists, else your home folder's parent of the unigent home.
set -euo pipefail
export UNIGENT_SETUP=1
source "$(dirname "$0")/lib.sh"
H="" ROOTS=""
while [ $# -gt 0 ]; do case "$1" in --roots) ROOTS=$2; shift 2 ;; *) H=$1; shift ;; esac; done
for t in claude git; do command -v "$t" >/dev/null || die "$t is not installed"; done
[ -n "${UNIGENT_PY:-}" ] || die "needs Python 3.8 or later (python3, python or py)"
H=${H:-${UNIGENT:-$HOME/unigent}}; H=${H/#\~/$HOME}
mkdir -p "$H" && H=$(native_path "$H")
case "$H/" in "$(native_path "$CODE")"/*) die "keep the home outside the plugin folder" ;; esac
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) echo "Windows (Git Bash) detected: keep Git for Windows installed; hooks and scripts run in Git Bash." ;;
esac
mkdir -p "$HOME/.config/unigent" && echo "$H" > "$HOME/.config/unigent/home"

T="$CODE/templates/home"
mkdir -p "$H/.claude" "$H/briefs" "$H/knowledge/patterns" "$H/groups" "$H/projects" "$H/history"
for f in registry.md ledger.md; do [ -f "$H/$f" ] || cp "$T/$f" "$H/$f"; done
[ -f "$H/knowledge/inbox.md" ] || cp "$T/inbox.md" "$H/knowledge/inbox.md"
[ -f "$H/.gitignore" ] || cp "$T/gitignore" "$H/.gitignore"
[ -f "$H/.claude/settings.json" ] || cp "$T/settings.json" "$H/.claude/settings.json"
if [ ! -f "$H/CLAUDE.md" ]; then cp "$T/CLAUDE.md" "$H/CLAUDE.md"
elif ! grep -qE '^@(\.unigent|templates)/orchestrator.md' "$H/CLAUDE.md"; then
  echo "note: $H/CLAUDE.md does not import @.unigent/orchestrator.md, so it misses the orchestrator rules"
fi
[ -f "$H/usage-mode" ] || echo green > "$H/usage-mode"
if [ -n "$ROOTS" ]; then native_path "${ROOTS/#\~/$HOME}" > "$H/roots" || die "no such folder: $ROOTS"
elif [ ! -f "$H/roots" ]; then
  if [ -d "$HOME/Developer" ]; then native_path "$HOME/Developer" > "$H/roots"; else native_path "$(dirname "$H")" > "$H/roots"; fi
fi
pyx -I "$CODE/scripts/sync_home.py"   # rules copy, start script, permissions
[ -d "$H/.git" ] || git -C "$H" init -q -b main

# Keep transcripts long enough for the history archive (user-level setting, backed up first).
mkdir -p "$HOME/.claude"; S="$HOME/.claude/settings.json"; [ -f "$S" ] || echo '{}' > "$S"
pyx -I - "$S" <<'PY'
import json, shutil, sys, time
p = sys.argv[1]; d = json.load(open(p))
if d.get("cleanupPeriodDays", 0) < 90:
    shutil.copy(p, p + ".bak-unigent-" + time.strftime("%Y%m%d%H%M%S"))
    d["cleanupPeriodDays"] = 90
    json.dump(d, open(p, "w"), indent=2)
PY

echo "unigent home: $H (private: keep it out of public remotes; it will hold client names and paths)"
echo "projects are discovered under: $(cat "$H/roots")  (edit $H/roots to change)"
echo "next: open the orchestrator with  $H/start  (or: cd $H && claude) and accept the trust prompt there"
echo "optional usage guard: unigent usage --install  (reads your 5-hour and weekly limits from the status line)"
