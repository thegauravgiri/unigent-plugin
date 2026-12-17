#!/usr/bin/env bash
# push.sh <project> [<branch>] [--dry-run]
# Pushes a task branch to the project's remote, only when the owner asked for it in so many words.
# Default branch: the one named on the "Branch:" line of the project's latest result.md, else the task's recorded branch.txt.
# Never forces, never pushes main/master/dev/develop/release/production branches, and refuses a branch with
# no commits beyond what the remote already has. Prints the project's base branch (registry Base), the branch a
# pull request or merge targets. --dry-run lists what would go out and changes nothing.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
PROJECT=${1:?usage: push.sh <project> [<branch>] [--dry-run]}; shift
BRANCH="" DRY=0
for a in "$@"; do case "$a" in --dry-run) DRY=1 ;; *) BRANCH=$a ;; esac; done
P=$(reg get "$PROJECT" Path) || die "unknown project: $PROJECT"
git -C "$P" rev-parse --git-dir >/dev/null 2>&1 || die "$PROJECT is not a git repository"

if [ -z "$BRANCH" ]; then
  H=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$PROJECT" 2>/dev/null || true)
  [ -f "$H/result.md" ] || die "no result.md for $PROJECT; name the branch: push.sh $PROJECT <branch>"
  for cand in $(grep -m1 -i '^Branch:' "$H/result.md" | tr -c 'A-Za-z0-9/._-' ' '); do
    if git -C "$P" show-ref --verify --quiet "refs/heads/$cand"; then BRANCH=$cand; break; fi
  done
  if [ -z "$BRANCH" ] && [ -f "$H/branch.txt" ]; then   # the recorded branch, when result.md does not name one
    cand=$(head -1 "$H/branch.txt" | tr -d '\r ')
    git -C "$P" show-ref --verify --quiet "refs/heads/$cand" && BRANCH=$cand
  fi
  [ -n "$BRANCH" ] || die "could not read a local branch from $H/result.md; name it: push.sh $PROJECT <branch>"
fi
git -C "$P" show-ref --verify --quiet "refs/heads/$BRANCH" || die "no local branch $BRANCH in $P"
case "$BRANCH" in
  main|master|dev|develop|development|production|prod|staging|release|release/*|hotfix/main)
    die "$BRANCH is a shared branch; unigent only pushes task branches. Push it yourself if you mean to." ;;
esac
REMOTE=$(git -C "$P" config "branch.$BRANCH.remote" 2>/dev/null || echo origin)
git -C "$P" remote get-url "$REMOTE" >/dev/null 2>&1 || die "no remote '$REMOTE' in $P"

TARGET=$(base_branch "$PROJECT" "$P")   # the base branch: what the commits below are measured against, and what a PR targets
git -C "$P" fetch -q "$REMOTE" 2>/dev/null || echo "note: could not fetch $REMOTE; comparing with the last known state"
if git -C "$P" show-ref --verify --quiet "refs/remotes/$REMOTE/$BRANCH"; then
  BASE="$REMOTE/$BRANCH"
  git -C "$P" merge-base --is-ancestor "$BASE" "$BRANCH" || die "$REMOTE/$BRANCH has commits that $BRANCH lacks; unigent never force-pushes. Pull or rebase first."
else
  DEF=$REMOTE/$TARGET   # a branch the remote does not have yet: what is new is what the base lacks
  git -C "$P" show-ref --verify --quiet "refs/remotes/$DEF" || DEF=$(git -C "$P" symbolic-ref -q --short "refs/remotes/$REMOTE/HEAD" 2>/dev/null || echo "$DEF")
  BASE=$(git -C "$P" merge-base "$BRANCH" "$DEF" 2>/dev/null || echo "")
fi
COMMITS=$(git -C "$P" log --format='  %h %s' ${BASE:+"$BASE"..}"$BRANCH")
[ -n "$COMMITS" ] || die "$BRANCH has nothing new for $REMOTE"
echo "$PROJECT: $BRANCH -> $REMOTE ($(git -C "$P" remote get-url "$REMOTE" | sed -E 's#^[a-z]+://[^@/]*@#https://#'))"
echo "$COMMITS"
echo "base branch: ${TARGET:-unknown} (open the pull request against it)"
if git -C "$P" log --format='%B' ${BASE:+"$BASE"..}"$BRANCH" | grep -qi '^co-authored-by:.*\(claude\|anthropic\)'; then
  die "a commit carries an AI co-author trailer; fix the commit before pushing"
fi
[ $DRY = 1 ] && { echo "(dry run: nothing pushed)"; exit 0; }

git -C "$P" push -u "$REMOTE" "$BRANCH"
ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "-" "-" pushed "$BRANCH"
echo "pushed $BRANCH to $REMOTE"
