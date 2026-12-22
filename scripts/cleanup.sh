#!/usr/bin/env bash
# cleanup.sh [<project>] [--dry-run] [--auto]
# Removes finished background sessions (done, stopped or failed) of registered projects, with their
# worktrees, but only when nothing would be lost: the worktree's branch is merged into the project's base
# branch (registry Base; unset = the remote's default branch): in origin/<base>, or in the local <base> when
# there is no remote, and it has no uncommitted or untracked files. Unmerged work is listed and left alone, and so is the
# project's current session while the registry says it is working or waiting for the owner.
# Then, once a project has no unigent sessions left in the list, removes merged leftover worktrees (L3
# helpers) and deletes fully merged task branches. Only unigent's own: sessions named <project>-…, and
# branches that a task folder recorded in branch.txt (or legacy worktree-* names) and that were created
# after onboarding. A branch with no record is never touched, whatever its name. The owner's own sessions, branches and worktrees are never touched.
#
# --auto (run by status.sh): quiet, and a finished session is removed only after 24 hours without
#   activity, so it stays visible in VS Code for a day. Merged leftovers go right away.
# The merge is checked here before `claude rm`, which protects only unpushed commits: once a branch is pushed
# it deletes the worktree, merged or not. The other way round, it counts local-only commits as unpushed even
# after a local merge, so the discard value it suggests is passed only after the same check.
# A project's shared working branch (reg Work) and its worktree are never removed, merged or not.
# A squash or rebase merge does not count as merged: that worktree stays until the owner removes it.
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

recorded() { # recorded <repo> <branch>: 0 if a task folder named it in branch.txt, or it is a legacy worktree-* name
  case "$2" in main|master|dev|develop|development|staging|production|prod|trunk|release|release/*|release-*) return 1 ;; esac
  case "$2" in worktree-*) return 0 ;; esac
  local c f; c=$(cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd -P) || return 1
  for f in "$c"/unigent/tasks/*/branch.txt; do
    [ -f "$f" ] && [ "$(head -1 "$f" | tr -d '\r' | sed 's/[[:space:]]*$//')" = "$2" ] && return 0
  done
  return 1
}

# BASEREF (set per project below): the ref "merged" is measured against, origin/<base> or local <base>.
merged() { # merged <repo-main> <worktree-path>: 0 if the worktree's HEAD is in BASEREF and it is clean
  local head; head=$(git -C "$2" rev-parse HEAD 2>/dev/null) || return 1
  [ -z "$(git -C "$2" status --porcelain --untracked-files=no 2>/dev/null)" ] || return 1
  git -C "$1" merge-base --is-ancestor "$head" "$BASEREF"
}
saved() { # saved <repo-main> <worktree-path>: merged, and no untracked files either
  merged "$1" "$2" && [ -z "$(git -C "$2" status --porcelain 2>/dev/null)" ]
}

# unsafe <repo-main> <project> <session-name>: prints why removing this session could lose work, or nothing.
# The task ID is the session name without "<project>-" and "-L<n>". Its worktree is the one in the task's
# worktree.txt, or else any worktree holding that task's folder. (A later branch also carries the folder of a
# merged task, so a match there can keep a session longer than needed, never remove one too early.)
unsafe() {
  local tid f wt found=0
  tid=${3#"$2"-}; tid=${tid%-L[0-3]}
  f="$(task_home "$1" "$tid")/worktree.txt"
  if [ -f "$f" ]; then
    wt=$(head -1 "$f" | tr -d '\r')
    if [ -d "$wt" ] && ! saved "$1" "$wt"; then echo "$wt"; fi
    return 0
  fi
  for wt in "$1"/.claude/worktrees/*/; do
    wt=${wt%/}; [ -d "$wt/.agent/tasks/$tid" ] || continue
    found=1
    if ! saved "$1" "$wt"; then echo "$wt"; return 0; fi
  done
  [ $found = 0 ] || return 0
  for wt in "$1"/.claude/worktrees/*/; do   # no record: any unmerged worktree could be this session's
    wt=${wt%/}; [ -d "$wt" ] || continue
    if ! saved "$1" "$wt"; then echo "its worktree is not recorded and $wt could be it"; return 0; fi
  done
}

# launching <repo> <task-id>: dispatch is still setting that task up (a marker younger than an hour).
launching() { [ -n "$(find "$(task_home "$1" "$2")" -maxdepth 1 -name launching -mmin -60 2>/dev/null)" ]; }

# sessions <project-path> <mode> <project-name>: "<id> <sessionId> <name>" for background sessions started in the project.
#   mode finished: done/stopped/failed only; mode any: every listed session
sessions() {
  agents_json --all | pyx -I -c '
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

# The fetches run side by side, each with a time limit: one unreachable remote must not hold up the rest. After a
# timeout the merged check uses the last fetched copy, which can only keep more than needed.
FETCH_LIMIT=${UNIGENT_FETCH_TIMEOUT:-10}
FETCH_DIR=$(mktemp -d); trap 'rm -rf "$FETCH_DIR"' EXIT
while IFS=$'\t' read -r NAME P _ _ _ _; do
  [ -z "$ONLY" ] || [ "$ONLY" = "$NAME" ] || continue
  git -C "$P" remote get-url origin >/dev/null 2>&1 || continue
  BASE=$(base_branch "$NAME" "$P"); [ -n "$BASE" ] || continue
  ( GIT_TERMINAL_PROMPT=0 pyx -I "$CODE/scripts/limit.py" "$FETCH_LIMIT" git -C "$P" fetch -q origin "$BASE" >/dev/null 2>&1
    [ $? != 124 ] || echo "$NAME: skipped: fetch of origin/$BASE took over ${FETCH_LIMIT}s; merged work is judged by the last fetched copy" > "$FETCH_DIR/$NAME" ) &
done < <(reg list)
wait
cat "$FETCH_DIR"/* 2>/dev/null || true

# A merged branch is noticed (and the after-merge hook run) before step 3 deletes it.
if [ $DRY = 0 ]; then pyx -I "$CODE/scripts/livechg.py" scan 2>/dev/null | sed 's/^/merged: /' || true; fi

reg list | while IFS=$'\t' read -r NAME P _ _ _ _; do
  [ -z "$ONLY" ] || [ "$ONLY" = "$NAME" ] || continue
  IS_GIT=0; git -C "$P" rev-parse --is-inside-work-tree >/dev/null 2>&1 && IS_GIT=1
  BASE="" BASEREF=HEAD
  if [ $IS_GIT = 1 ]; then
    BASE=$(base_branch "$NAME" "$P")
    if [ -n "$BASE" ]; then
      BASEREF=$(base_ref "$P" "$BASE")
      if [ -z "$BASEREF" ]; then BASEREF=HEAD; BASE=$(git -C "$P" rev-parse --abbrev-ref HEAD 2>/dev/null || echo HEAD); fi
    fi
  fi

  # The shared worktree is locked before any `claude rm`, so removing a session cannot take it along.
  WORK="" SHARED=""
  if [ $IS_GIT = 1 ]; then WORK=$(work_branch "$NAME"); fi
  if [ -n "$WORK" ]; then
    SHARED=$(branch_checkout "$P" "$WORK")
    if [ -n "$SHARED" ] && [ -d "$SHARED" ] && [ $DRY = 0 ]; then lock_worktree "$SHARED"; fi
  fi

  # 1. finished sessions
  sessions "$P" finished "$NAME" | while read -r ID SID SNAME; do
    if [ $AUTO = 1 ] && [ -n "$(find "$HOME/.claude/projects" -name "$SID.jsonl" -mmin -1440 2>/dev/null | head -1)" ]; then
      continue   # active within 24h: keep it visible
    fi
    if [ "$ID" = "$(reg get "$NAME" Session)" ]; then
      case "$(reg get "$NAME" Status)" in working|needs-input|paused)
        say "$NAME: kept session $ID: the registry says it is working, waiting for you or paused"; continue ;; esac
    fi
    if [ $IS_GIT = 1 ]; then
      WHY=$(unsafe "$P" "$NAME" "$SNAME")
      if [ -n "$WHY" ]; then
        say "$NAME: kept session $ID ($WHY): not merged into $BASEREF yet, or has uncommitted or untracked files"; continue
      fi
    fi
    if [ $DRY = 1 ]; then say "$NAME: would remove session $ID ($SNAME) and its worktree, if it has one (nothing unmerged into $BASEREF, no uncommitted files)"; continue; fi
    OUT=$(claude rm "$ID" 2>&1)
    if printf '%s' "$OUT" | grep -q '^removed'; then say "$NAME: removed session $ID ($SNAME)"; continue; fi
    WT=$(printf '%s' "$OUT" | sed -n 's/.*worktree is still at “\(.*\)”.*/\1/p' | head -1)
    DISCARD=$(printf '%s' "$OUT" | grep -oE -- '--discard-unpushed [0-9a-f]+@[0-9a-f]+' | head -1 | awk '{print $2}')
    if [ -n "$WT" ] && [ -n "$DISCARD" ] && [ $IS_GIT = 1 ] && [ "$WT" != "$SHARED" ] && merged "$P" "$WT"; then
      claude rm "$ID" --discard-unpushed "$DISCARD" >/dev/null && say "$NAME: removed session $ID and its merged worktree"
    else
      say "$NAME: kept session $ID (${WT:-no worktree}): not merged into $BASEREF yet, or has uncommitted changes"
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
      if [ -n "$WORK" ] && { [ "$BR" = "$WORK" ] || [ "$WT" = "$SHARED" ]; }; then continue; fi
      recorded "$P" "$BR" || continue       # no task recorded this branch: not ours
      ours "$P" "$BR" "$MARK" || continue   # existed before onboarding: not ours
      if merged "$P" "$WT"; then
        # A dispatch running meanwhile: its new worktree has no commits yet, so it looks merged. The marker is
        # checked first and the sessions again after it, because dispatch removes it only after the launch.
        launching "$P" "$(basename "$WT")" && continue
        [ -z "$(sessions "$P" any "$NAME")" ] || continue
        if [ $DRY = 1 ]; then say "$NAME: would remove worktree $(basename "$WT") and branch $BR (merged into $BASEREF)"; continue; fi
        git -C "$P" worktree remove --force "$WT" && git -C "$P" branch -D "$BR" >/dev/null && say "$NAME: removed worktree $(basename "$WT") and branch $BR (merged into $BASEREF)"
      else
        say "$NAME: kept worktree $(basename "$WT") (branch $BR not merged into $BASEREF, or has uncommitted changes)"
      fi
    done
    if [ $DRY = 0 ]; then git -C "$P" worktree prune; fi
  fi
  # 3. merged task branches no worktree uses: every recorded branch plus legacy worktree-* names
  RECS=$(for f in "$(cd "$P" && cd "$(git rev-parse --git-common-dir)" && pwd -P)"/unigent/tasks/*/branch.txt; do
    [ -f "$f" ] && head -1 "$f" | tr -d '\r' | sed 's/[[:space:]]*$//'; done)
  for BR in $( { git -C "$P" for-each-ref --format='%(refname:short)' 'refs/heads/worktree-*'; printf '%s\n' "$RECS"; } | sort -u); do
    [ -n "$BR" ] && git -C "$P" show-ref --verify --quiet "refs/heads/$BR" || continue
    [ "$BR" != "$WORK" ] || continue
    recorded "$P" "$BR" || continue
    ours "$P" "$BR" "$MARK" || continue
    if ! git -C "$P" worktree list --porcelain | grep -qxF "branch refs/heads/$BR" && git -C "$P" merge-base --is-ancestor "$BR" "$BASEREF"; then
      if [ $DRY = 1 ]; then say "$NAME: would delete branch $BR (merged into $BASEREF)"; continue; fi
      # -D, because -d judges against the checked-out branch, not the base; the check above is the safeguard
      git -C "$P" branch -D "$BR" >/dev/null && say "$NAME: deleted branch $BR (merged into $BASEREF)"
    fi
  done
done
exit 0
