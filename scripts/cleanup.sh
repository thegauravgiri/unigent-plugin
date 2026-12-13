#!/usr/bin/env bash
# cleanup.sh [<project>] [--dry-run] [--auto]
# Removes finished background sessions (done, stopped or failed) of registered projects, with their
# worktrees, but only when nothing would be lost: the worktree's branch is merged into the main checkout's
# HEAD and has no uncommitted changes to tracked files. Unmerged work is listed and left alone.
# Then, once a project has no unigent sessions left in the list, removes merged leftover worktrees (L3
# helpers) and deletes fully merged worktree-* branches. Only unigent's own: sessions named <project>-…,
# and branches created after onboarding. The owner's own sessions, branches and worktrees are never touched.
#
# --auto (run by status.sh): quiet, and a finished session is removed only after 24 hours without
#   activity, so it stays visible in VS Code for a day. Merged leftovers go right away.
# `claude rm` counts local-only commits as unpushed even after a local merge, so the discard value it
# suggests is passed only after this script has checked the merge itself.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

ONLY="" DRY=0 AUTO=0
for a in "$@"; do case $a in --dry-run) DRY=1 ;; --auto) AUTO=1 ;; *) ONLY=$a ;; esac; done
say() { if [ $AUTO = 1 ] && [[ "$1" == *": kept "* ]]; then return; fi; echo "$1"; }

# Branches and worktrees count as unigent's only if created after the project was onboarded: the marker
# <git common dir>/unigent/onboarded holds that time (written by onboard.sh; created now if missing, so
# anything that already existed is never touched).
marker() { # marker <repo>: epoch of onboarding
  local m; m="$(cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent/onboarded"
  if [ ! -f "$m" ]; then mkdir -p "$(dirname "$m")"; date +%s > "$m"; fi
  cat "$m"
}
ours() { # ours <repo> <branch> <marker>: 0 if the branch was created after onboarding
  local log t; log=$(git -C "$1" rev-parse --git-path "logs/refs/heads/$2")
  case "$log" in /*) ;; *) log="$1/$log" ;; esac
  [ -f "$log" ] || return 1
  t=$(head -1 "$log" | sed -E 's/^[0-9a-f]+ [0-9a-f]+ .*> ([0-9]+) [-+][0-9]{4}.*/\1/')
  [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -ge "$3" ]
}

merged() { # merged <repo-main> <worktree-path>: 0 if the worktree's HEAD is in main's HEAD and it is clean
  local head; head=$(git -C "$2" rev-parse HEAD 2>/dev/null) || return 1
  [ -z "$(git -C "$2" status --porcelain --untracked-files=no 2>/dev/null)" ] || return 1
  git -C "$1" merge-base --is-ancestor "$head" HEAD
}

# sessions <project-path> <mode> <project-name>: "<id> <sessionId> <name>" for background sessions started in the project.
#   mode finished: done/stopped/failed only; mode any: every listed session
sessions() {
  agents_json --all | python3 -I -c '
import json, os, sys
p, mode = os.path.realpath(sys.argv[1]), sys.argv[2]
for s in json.load(sys.stdin):
    c = os.path.realpath(s.get("cwd", "") or "/")
    if s.get("kind") != "background" or not s.get("id") or not (c == p or c.startswith(p + os.sep)):
        continue
    if not s.get("name", "").startswith(sys.argv[3] + "-"):
        continue   # not dispatched by unigent: never touch sessions of the owner
    if mode == "any" or s.get("state") in ("done", "stopped", "failed"):
        print(s["id"], s.get("sessionId", "-"), s.get("name", ""))' "$1" "$2" "$3"
}

reg list | while IFS=$'\t' read -r NAME P _ _ _ _; do
  [ -z "$ONLY" ] || [ "$ONLY" = "$NAME" ] || continue
  IS_GIT=0; git -C "$P" rev-parse --is-inside-work-tree >/dev/null 2>&1 && IS_GIT=1

  # 1. finished sessions
  sessions "$P" finished "$NAME" | while read -r ID SID SNAME; do
    if [ $AUTO = 1 ] && [ -n "$(find "$HOME/.claude/projects" -name "$SID.jsonl" -mmin -1440 2>/dev/null | head -1)" ]; then
      continue   # active within 24h: keep it visible
    fi
    if [ $DRY = 1 ]; then say "$NAME: would remove session $ID ($SNAME), with its worktree only if merged"; continue; fi
    OUT=$(claude rm "$ID" 2>&1)
    if printf '%s' "$OUT" | grep -q '^removed'; then say "$NAME: removed session $ID ($SNAME)"; continue; fi
    WT=$(printf '%s' "$OUT" | sed -n 's/.*worktree is still at “\(.*\)”.*/\1/p' | head -1)
    DISCARD=$(printf '%s' "$OUT" | grep -oE -- '--discard-unpushed [0-9a-f]+@[0-9a-f]+' | head -1 | awk '{print $2}')
    if [ -n "$WT" ] && [ -n "$DISCARD" ] && [ $IS_GIT = 1 ] && merged "$P" "$WT"; then
      claude rm "$ID" --discard-unpushed "$DISCARD" >/dev/null && say "$NAME: removed session $ID and its merged worktree"
    else
      say "$NAME: kept session $ID (${WT:-no worktree}): not merged into $(git -C "$P" rev-parse --abbrev-ref HEAD 2>/dev/null || echo main) yet, or has uncommitted changes"
    fi
  done

  [ $IS_GIT = 1 ] || continue
  MARK=$(marker "$P")
  # 2. leftover worktrees: only when no session of this project is listed any more, so a running or
  #    recently finished session never loses its worktree (a fresh worktree with no commits looks "merged").
  if [ -d "$P/.claude/worktrees" ] && [ -z "$(sessions "$P" any "$NAME")" ]; then
    for WT in "$P"/.claude/worktrees/*/; do
      [ -d "$WT" ] || continue; WT=${WT%/}
      git -C "$P" worktree list --porcelain | grep -qxF "worktree $WT" || continue
      BR=$(git -C "$WT" rev-parse --abbrev-ref HEAD)
      ours "$P" "$BR" "$MARK" || continue   # existed before onboarding: not ours
      if merged "$P" "$WT"; then
        if [ $DRY = 1 ]; then say "$NAME: would remove merged worktree $(basename "$WT") and branch $BR"; continue; fi
        git -C "$P" worktree remove --force "$WT" && git -C "$P" branch -D "$BR" >/dev/null && say "$NAME: removed merged worktree $(basename "$WT") and branch $BR"
      else
        say "$NAME: kept worktree $(basename "$WT") (branch $BR not merged)"
      fi
    done
    if [ $DRY = 0 ]; then git -C "$P" worktree prune; fi
  fi
  # 3. merged worktree-* branches no worktree uses
  for BR in $(git -C "$P" for-each-ref --format='%(refname:short)' 'refs/heads/worktree-*'); do
    ours "$P" "$BR" "$MARK" || continue
    if ! git -C "$P" worktree list --porcelain | grep -qxF "branch refs/heads/$BR" && git -C "$P" merge-base --is-ancestor "$BR" HEAD; then
      if [ $DRY = 1 ]; then say "$NAME: would delete merged branch $BR"; continue; fi
      git -C "$P" branch -d "$BR" >/dev/null && say "$NAME: deleted merged branch $BR"
    fi
  done
done
exit 0
