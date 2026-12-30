#!/usr/bin/env bash
# pr.sh <project> [<branch>] [--dry-run] [--title <text>] [--body-file <file>] [--no-proof]
# Pushes a task branch and opens a pull request into the project's base branch (registry Base; unset = the
# remote's default branch), on any git host: GitHub and GitHub Enterprise (gh), Azure DevOps (az repos), GitLab
# (glab), chosen from the remote URL. With no CLI for the host, or an unknown host, it pushes and prints the web
# link to open one. Title and description come from the task's result.md (and handoff.md for live-change steps)
# unless --title / --body-file are given; the plugin adds no attribution line and strips none.
# Never force-pushes, refuses shared branches like `unigent push`, and reports an open PR for the branch instead
# of opening a second one. After creating it, reports the PR id/URL and whether it merges cleanly, or the
# conflicting files. --dry-run shows branch, remote, target, title and commits and changes nothing.
# When the branch's task captured visible output, one "Screenshots for review" comment with its GIFs is posted
# (proof.py; the screenshot PDF stays local). That step never fails the command; --no-proof skips it.
# With an account preference for the project (`unigent prefs`), that account is selected first, or nothing is pushed.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
PROJECT=${1:?usage: pr.sh <project> [<branch>] [--dry-run] [--title <text>] [--body-file <file>]}; shift
BRANCH="" DRY=0 TITLE="" BODYFILE="" NOPROOF=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --no-proof) NOPROOF=1 ;;
    --title) TITLE=${2:?--title needs a value}; shift ;;
    --body-file) BODYFILE=${2:?--body-file needs a file}; shift ;;
    -*) die "unknown option $1" ;;
    *) BRANCH=$1 ;;
  esac; shift
done
[ -z "$BODYFILE" ] || [ -f "$BODYFILE" ] || die "no such file: $BODYFILE"
P=$(reg get "$PROJECT" Path) || die "unknown project: $PROJECT"
git -C "$P" rev-parse --git-dir >/dev/null 2>&1 || die "$PROJECT is not a git repository"

[ -n "$BRANCH" ] || BRANCH=$(task_branch "$PROJECT" "$P")
git -C "$P" show-ref --verify --quiet "refs/heads/$BRANCH" || die "no local branch $BRANCH in $P"
case "$BRANCH" in
  main|master|dev|develop|development|production|prod|staging|release|release/*|hotfix/main)
    die "$BRANCH is a shared branch; unigent only opens pull requests from task branches. Do it yourself if you mean to." ;;
esac
if [ "$BRANCH" = "$(work_branch "$PROJECT")" ]; then
  die "$BRANCH is $PROJECT's shared working branch; unigent opens no pull request from it. Run unigent release $PROJECT, then push the base branch."
fi
REMOTE=$(git -C "$P" config "branch.$BRANCH.remote" 2>/dev/null || echo origin)
URL=$(git -C "$P" remote get-url "$REMOTE" 2>/dev/null) || die "no remote '$REMOTE' in $P"
TARGET=$(base_branch "$PROJECT" "$P")
[ -n "$TARGET" ] || die "cannot tell the target branch; set it: unigent reg set $PROJECT Base <branch>"
[ "$TARGET" != "$BRANCH" ] || die "$BRANCH is the target branch itself; nothing to open a pull request from"
SAFE_URL=$(printf '%s' "$URL" | sed -E 's#^([a-z+]+://)[^@/]*@#\1#')   # never print credentials in a URL

use_account "$PROJECT" "$P" "$REMOTE" "$DRY"
git -C "$P" ${GIT_AUTH[@]+"${GIT_AUTH[@]}"} fetch -q "$REMOTE" 2>/dev/null || echo "note: could not fetch $REMOTE; comparing with the last known state"
git -C "$P" show-ref --verify --quiet "refs/remotes/$REMOTE/$TARGET" || die "$REMOTE has no branch $TARGET (the target). Set the right one: unigent reg set $PROJECT Base <branch>"
PUSHED=0
if git -C "$P" show-ref --verify --quiet "refs/remotes/$REMOTE/$BRANCH"; then
  git -C "$P" merge-base --is-ancestor "$REMOTE/$BRANCH" "$BRANCH" || die "$REMOTE/$BRANCH has commits that $BRANCH lacks; unigent never force-pushes. Pull or merge first."
  [ "$(git -C "$P" rev-parse "$REMOTE/$BRANCH")" = "$(git -C "$P" rev-parse "$BRANCH")" ] && PUSHED=1
fi
RANGE="$REMOTE/$TARGET..$BRANCH"
COMMITS=$(git -C "$P" log --format='  %h %s' "$RANGE")
[ -n "$COMMITS" ] || die "$BRANCH has nothing new for $REMOTE/$TARGET"
if git -C "$P" log --format='%B' "$RANGE" | grep -qi '^co-authored-by:.*\(claude\|anthropic\)'; then
  die "a commit carries an AI co-author trailer; fix the commit before opening a pull request"
fi

# title and description: flags first, then the task's result.md when it describes this branch, else the commits
TMP=$(mktemp -d "${TMPDIR:-/tmp}/unigent-pr.XXXXXX"); trap 'rm -rf "$TMP"' EXIT
H=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$PROJECT" 2>/dev/null || true)
RT="" RB=""
if [ -n "$H" ] && [ -f "$H/result.md" ]; then
  PR_BRANCH=$BRANCH pyx -I "$CODE/scripts/pr.py" body "$H/result.md" "$H/handoff.md" > "$TMP/gen" 2>/dev/null || : > "$TMP/gen"
  RT=$(head -1 "$TMP/gen"); RB=$(sed 1d "$TMP/gen")
fi
[ -n "$TITLE" ] || TITLE=$RT
[ -n "$TITLE" ] || TITLE=$(git -C "$P" log -1 --format=%s "$BRANCH")
if [ -z "$BODYFILE" ]; then
  [ -n "$RB" ] || RB=$(printf '## Commits\n\n%s' "$(git -C "$P" log --format='- %s' "$RANGE")")
  printf '%s\n' "$RB" > "$TMP/body.md"; BODYFILE=$TMP/body.md
fi

INFO=$(pyx -I "$CODE/scripts/pr.py" host "$URL" "$BRANCH" "$TARGET")
kind=$(printf '%s\n' "$INFO" | sed -n 's/^kind=//p'); WEB=$(printf '%s\n' "$INFO" | sed -n 's/^web=//p')
COMPARE=$(printf '%s\n' "$INFO" | sed -n 's/^compare=//p')
case $kind in github) CLI=gh ;; azure) CLI=az ;; gitlab) CLI=glab ;; *) CLI="" ;; esac

# the project's preview link pattern, if set ({pr} and {branch}); unigent never deploys and does not wait for it
preview_url() { # preview_url <pr id>
  local u; u=$(reg get "$PROJECT" Preview 2>/dev/null || true)
  case $u in ''|-) return 0 ;; esac
  case $u in *'{pr}'*) [ -n "$1" ] || return 0 ;; esac
  local slug; slug=$(printf '%s' "$BRANCH" | tr -c 'A-Za-z0-9' '-')
  u=${u//\{pr\}/$1}; printf '%s' "${u//\{branch\}/$slug}"
}
proof_step() { # proof_step <pr id> [--dry-run]
  [ $NOPROOF = 0 ] || return 0
  pyx -I "$CODE/scripts/proof.py" publish --repo "$P" --branch "$BRANCH" --target "$REMOTE/$TARGET" --kind "$kind" \
    --web "$WEB" --pr "$1" --preview "$(preview_url "$1")" ${2:+"$2"} \
    || echo "note: could not post the screenshots; the pull request itself is not affected"
}

echo "$PROJECT: $BRANCH -> $REMOTE ($SAFE_URL), pull request into $TARGET"
echo "host: $kind${CLI:+ (via $CLI)}"
echo "title: $TITLE"
echo "$COMMITS"
if [ $DRY = 1 ]; then
  [ $PUSHED = 1 ] && echo "$BRANCH is already on $REMOTE" || echo "would push $BRANCH to $REMOTE"
  proof_step "" --dry-run
  echo "(dry run: nothing pushed, no pull request opened)"; exit 0
fi

if [ $PUSHED = 0 ]; then
  git -C "$P" ${GIT_AUTH[@]+"${GIT_AUTH[@]}"} push -u "$REMOTE" "$BRANCH"
  ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "-" "-" pushed "$BRANCH"
  echo "pushed $BRANCH to $REMOTE"
fi
if [ -z "$CLI" ] || ! command -v "$CLI" >/dev/null 2>&1; then
  if [ -z "$CLI" ]; then echo "unknown git host: pushed only. Open the pull request into $TARGET yourself:"
  else echo "$CLI is not installed: pushed only. Open the pull request into $TARGET at:"; fi
  echo "${COMPARE:-${WEB:-$SAFE_URL}}"
  proof_step ""
  exit 0
fi

# pr_json: the open PR for this branch and target as JSON (empty when none)
pr_json() {
  case $kind in
    github) (cd "$P" && gh pr list --head "$BRANCH" --base "$TARGET" --state open --json number,url,mergeable 2>/dev/null) ;;
    azure)  (cd "$P" && az repos pr list --source-branch "$BRANCH" --target-branch "$TARGET" --status active --output json 2>/dev/null) ;;
    gitlab) (cd "$P" && glab mr list --source-branch "$BRANCH" --target-branch "$TARGET" -F json 2>/dev/null) ;;
  esac
}
parse() { pyx -I "$CODE/scripts/pr.py" parse "$kind" "${1:-[]}"; }   # prints "id<TAB>url<TAB>state"
web_url() { # the page of PR <id>: Azure's API answers with an API URL
  if [ "$kind" = azure ]; then echo "$WEB/pullrequest/$1"; else echo "$2"; fi
}

# conflicting_files: files that clash when $REMOTE/$TARGET is merged into the branch, found in a throwaway worktree
conflicting_files() {
  local wt="$TMP/merge" out
  git -C "$P" worktree add -q --detach "$wt" "$BRANCH" 2>/dev/null || return 0
  git -C "$wt" merge --no-commit --no-ff "$REMOTE/$TARGET" >/dev/null 2>&1 || true
  out=$(git -C "$wt" diff --name-only --diff-filter=U 2>/dev/null || true)
  git -C "$wt" merge --abort >/dev/null 2>&1 || true
  git -C "$P" worktree remove --force "$wt" >/dev/null 2>&1 || true
  [ -z "$out" ] || printf '%s\n' "$out" | sed 's/^/  /'
}

report() { # <id> <url> <state>
  # the after-merge hook gets the pull request id from here; a conflict is counted in the usage report
  local th; th=$(task_home "$P" "$(reg get "$PROJECT" "Task ID")" 2>/dev/null || true)
  if [ -n "$th" ] && [ -d "$th" ]; then printf '%s %s\n' "$1" "$2" > "$th/pr.txt"; fi
  if [ "$3" = conflict ]; then ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "-" "-" pr-conflict "$BRANCH"; fi
  echo "pull request #$1: $(web_url "$1" "$2")"
  case $3 in
    clean) echo "merge status: merges cleanly into $TARGET" ;;
    conflict)
      echo "merge status: CONFLICTS with $TARGET; conflicting files:"
      local f; f=$(conflicting_files)
      if [ -n "$f" ]; then printf '%s\n' "$f"; else echo "  (could not work them out locally; open the pull request to see them)"; fi
      echo "fix: merge $REMOTE/$TARGET into $BRANCH, resolve, rerun the checks, then push again" ;;
    *) echo "merge status: not known yet (the host is still checking); look at the pull request in a minute" ;;
  esac
}

EX=$(parse "$(pr_json || true)" || true)
if [ -n "$EX" ]; then
  IFS=$'\t' read -r id purl state <<< "$EX"
  echo "an open pull request for $BRANCH already exists; not opening another"
  report "$id" "$purl" "$state"
  U=$(preview_url "$id"); [ -z "$U" ] || echo "preview: $U"
  proof_step "$id"
  exit 0
fi

case $kind in
  github) (cd "$P" && gh pr create --head "$BRANCH" --base "$TARGET" --title "$TITLE" --body-file "$BODYFILE") > "$TMP/created" ;;
  azure)  (cd "$P" && az repos pr create --source-branch "$BRANCH" --target-branch "$TARGET" --title "$TITLE" --description "$(cat "$BODYFILE")" --output json) > "$TMP/created" ;;
  gitlab) (cd "$P" && glab mr create --source-branch "$BRANCH" --target-branch "$TARGET" --title "$TITLE" --description "$(cat "$BODYFILE")" --yes) > "$TMP/created" ;;
esac || die "could not create the pull request ($CLI failed); $BRANCH is pushed. Open it at: ${COMPARE:-$WEB}"
ledger "$(reg get "$PROJECT" "Task ID")" "$PROJECT" "-" "-" pr "$BRANCH"
n=0; state=unknown; id="" purl=""
while :; do
  EX=$(parse "$(pr_json || true)" || true)
  if [ -n "$EX" ]; then IFS=$'\t' read -r id purl state <<< "$EX"; fi
  n=$((n+1)); { [ "$state" != unknown ] || [ $n -ge "${UNIGENT_PR_POLLS:-5}" ]; } && break
  sleep "${UNIGENT_PR_WAIT:-2}"
done
if [ -z "$id" ]; then
  echo "pull request opened: $(grep -Eo 'https?://[^ ]+' "$TMP/created" | head -1)"; echo "merge status: not known yet"
  echo "note: run unigent pr again to post any screenshots"; exit 0
fi
echo "opened a pull request into $TARGET"
report "$id" "$purl" "$state"
U=$(preview_url "$id"); [ -z "$U" ] || echo "preview: $U"
proof_step "$id"
