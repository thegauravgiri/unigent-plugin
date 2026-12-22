#!/usr/bin/env bash
# release.sh <project> [--dry-run]
# Goes live from a shared working branch: fast-forwards the project's base branch (registry Base; unset = the
# remote's default branch) to the Work branch. Local only: nothing is pushed, forced or merged. Refused while a
# task of the project is working, or when the base has commits the Work branch lacks.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

PROJECT="" DRY=0
for a in "$@"; do case $a in --dry-run) DRY=1 ;; -*) die "unknown option $a" ;; *) PROJECT=$a ;; esac; done
[ -n "$PROJECT" ] || die "usage: release.sh <project> [--dry-run]"
P=$(reg get "$PROJECT" Path) || die "unknown project: $PROJECT"
WORK=$(work_branch "$PROJECT")
[ -n "$WORK" ] || die "$PROJECT has no shared working branch (unigent reg set $PROJECT Work <branch>)"
git -C "$P" rev-parse --git-dir >/dev/null 2>&1 || die "$PROJECT is not a git repository"
BASE=$(base_branch "$PROJECT" "$P")
[ -n "$BASE" ] && [ "$BASE" != "$WORK" ] || die "cannot tell $PROJECT's base branch; set it: unigent reg set $PROJECT Base <branch>"
git -C "$P" show-ref --verify --quiet "refs/heads/$WORK" || die "no local branch $WORK yet; nothing to release"
if task_sessions | awk -F'\t' '$2 == "working" {print $3}' | grep -qE "^$PROJECT-[0-9]{8}-[0-9]{4}-"; then
  die "a task of $PROJECT is working on $WORK; release when it has finished"
fi
if git -C "$P" remote get-url origin >/dev/null 2>&1; then
  GIT_TERMINAL_PROMPT=0 git -C "$P" fetch -q origin "$BASE" >/dev/null 2>&1 || echo "warning: could not fetch origin $BASE; using the last known state"
fi

OLD=$(git -C "$P" rev-parse --verify -q "refs/heads/$BASE" || true)
FROM=""
for ref in "refs/heads/$BASE" "refs/remotes/origin/$BASE"; do
  git -C "$P" show-ref --verify --quiet "$ref" || continue
  git -C "$P" merge-base --is-ancestor "$ref" "refs/heads/$WORK" \
    || die "${ref#refs/*/} has commits that $WORK lacks, so this is not a fast-forward. Merge it into $WORK first (in the $WORK worktree: git merge ${ref#refs/*/}), test, then release."
  FROM=${FROM:-$ref}
done
[ -n "$FROM" ] || die "base branch $BASE exists neither locally nor on origin"
COMMITS=$(git -C "$P" log --format='  %h %s' "$FROM..refs/heads/$WORK")
if [ -z "$COMMITS" ]; then echo "$PROJECT: nothing to release; $BASE already has everything on $WORK"; exit 0; fi

echo "$PROJECT: $WORK -> $BASE"
echo "$COMMITS"
WT=$(branch_checkout "$P" "$WORK")
if [ -n "$WT" ] && [ -n "$(git -C "$WT" status --porcelain 2>/dev/null)" ]; then
  echo "note: $WT has uncommitted changes; they are not part of this release"
fi
[ $DRY = 0 ] || { echo "(dry run: nothing changed)"; exit 0; }

CO=$(branch_checkout "$P" "$BASE")
if [ -n "$CO" ]; then   # checked out somewhere: move it there, so that working copy stays consistent
  git -C "$CO" merge -q --ff-only "refs/heads/$WORK" || die "could not fast-forward $BASE in $CO (local changes in the way?); nothing was released"
else
  git -C "$P" update-ref "refs/heads/$BASE" "refs/heads/$WORK" "${OLD:-0000000000000000000000000000000000000000}"
fi
ledger "-" "$PROJECT" "-" "-" released "$WORK -> $BASE"
echo "released: local $BASE is now at $(git -C "$P" rev-parse --short "refs/heads/$BASE")"
echo "not pushed. When you want it published: git -C $(printf '%q' "$P") push origin $BASE   (or ask the orchestrator to)"
