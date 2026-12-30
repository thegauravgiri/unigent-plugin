#!/usr/bin/env bash
# onboard.sh <project> <path> [--group <g>] [--tool claude|antigravity] [--gitignore] [--dormant] [--base <branch>|-]
# onboard.sh --pick <selection> [--gitignore] [--dormant]
# onboard.sh --activate <project> [--gitignore]
# onboard.sh --split <project> [--gitignore]   (a folder holding several repos -> one project per repo)
# onboard.sh --set-group <project> <group|->
# onboard.sh --gitignore-only <project>
#
# Registers projects after the owner has confirmed them. Projects stay outside unigent.
#   A project with a CLAUDE.md, AGENTS.md or CLAUDE.local.md is registered idle (ready). One without, or with --dormant, is
#   registered dormant: known by name, prepared on first use with --activate.
# --setup <project> [--store home|project] [--setup-cmd C]... [--test-cmd C] [--apply]: proposes the worktree setup and test
#   commands the repo shows (lockfiles, test runner). Without --apply it only prints; on a terminal it asks. --apply saves it:
#   in the home (default) or, with --store project, in .unigent/project.conf for teammates (pinned by hash).
# --pick takes the numbers or names from scripts/discover.py, comma-separated, or: recent:<n>, ready (has rules
#   and is trusted), all.
# Task records (.agent/tasks/<id>/) are committed with the work, so .agent/ is not ignored (a project set to
# `Records local` is the exception: dispatch excludes it). Optional
# --gitignore hides .claude/worktrees/ and CLAUDE.local.md from git status via the clone's info/exclude.
# Base branch: onboarding reads the remote's default branch; when a dev/develop-style branch exists on the remote
# and recent merge commits target it, it proposes that as the project's Base and asks once (on a terminal;
# --base <branch> sets it, --base - keeps the default, and a non-interactive run keeps the default and prints the
# proposal for the orchestrator to put to the owner). `unigent reg set <project> Base <branch>` changes it later.
# A group is wired in through CLAUDE.local.md (one @import line), so no tracked file in the repo changes.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ensure_ignored() { # ensure_ignored <path> <add:0|1>: optional, cosmetic. Hides .claude/worktrees/ (made by
  # background sessions) and CLAUDE.local.md (group import) from git status via the clone's info/exclude.
  # .agent/ is NOT ignored: task records are committed with the work.
  local p=$1 ex rel line
  [ "$2" = 1 ] || return 0
  git -C "$p" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  rel=$(pyx -I -c 'import os,sys;print(os.path.relpath(sys.argv[1],sys.argv[2]))' "$(cd "$p" && pwd -P)" "$(cd "$(git -C "$p" rev-parse --show-toplevel)" && pwd -P)")
  line="/"; if [ "$rel" != "." ]; then line="/$rel/"; fi
  ex=$(exclude_file "$p"); mkdir -p "$(dirname "$ex")"; touch "$ex"
  grep -qxF "# unigent" "$ex" || echo "# unigent" >> "$ex"
  for e in ".claude/worktrees/" "CLAUDE.local.md"; do
    grep -qxF "$line$e" "$ex" || echo "$line$e" >> "$ex"
  done
  echo "  hid .claude/worktrees/ and CLAUDE.local.md from git status via $ex"
}


wire_group() { # wire_group <project>: import the group's rules via CLAUDE.local.md, then sync its skills
  local name=$1 p g import
  p=$(reg get "$name" Path); g=$(reg get "$name" Group)
  [ "$g" != "-" ] || return 0
  import="@$UNIGENT/groups/$g/CLAUDE.md"
  touch "$p/CLAUDE.local.md"
  # one group only: drop any other unigent group import first
  pyx -I - "$p/CLAUDE.local.md" "$import" <<'PY'
import sys
f, imp = sys.argv[1], sys.argv[2]
lines = [l for l in open(f).read().splitlines() if not (l.startswith("@") and "/unigent/groups/" in l)]
lines.append(imp)
open(f, "w").write("\n".join(lines).strip() + "\n")
PY
  echo "  group $g imported via $p/CLAUDE.local.md"
  "$CODE/scripts/sync-groups.sh" "$g" | sed 's/^/  /'
}

propose_base() { # propose_base <name> <path> <chosen>: set Base from --base, or detect and ask once
  local name=$1 p=$2 chosen=$3 hit b why ans
  git -C "$p" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  if [ -n "$chosen" ]; then
    [ "$chosen" = "-" ] || { reg set "$name" "Base=$chosen" && echo "  base branch: $chosen"; }
    return 0
  fi
  hit=$(detect_base "$p"); [ -n "$hit" ] || return 0
  b=${hit%% *}; why=${hit#* }
  if [ -t 0 ] && [ "${UNIGENT_NONINTERACTIVE:-0}" != 1 ]; then
    printf '  %s: %s. Use %s as the base branch for task branches and merges? [y/N] ' "$name" "$why" "$b"
    read -r ans || ans=n
    case "$ans" in [yY]*) reg set "$name" "Base=$b" && echo "  base branch: $b" ;; *) echo "  base branch: remote default (change later: unigent reg set $name Base <branch>)" ;; esac
  else
    echo "  base-proposal: $b ($why). Ask the owner once; to accept: unigent reg set $name Base $b. Kept the remote default for now."
  fi
}

propose_setup() { # propose_setup <name> <store> <apply 0|1> <test-cmd> [--setup C]...: show what the repo suggests, save on confirmation
  local name=$1 store=$2 apply=$3 tcmd=$4 p cur ans; shift 4
  p=$(reg get "$name" Path)
  git -C "$p" rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "  $name is not a git repository: no worktree setup to propose"; return 0; }
  echo "  proposed worktree setup for $name (what the repo shows):"
  if [ $# -gt 0 ] || [ -n "$tcmd" ]; then
    { while [ $# -gt 0 ]; do [ "$1" != --setup ] || printf 'setup: %s\n' "$2"; shift 2; done; [ -z "$tcmd" ] || printf 'test: %s\n' "$tcmd"; } | sed 's/^/    /'
  fi
  pyx -I "$CODE/scripts/projcfg.py" detect "$p" | sed 's/^/    /'
  cur=$(pyx -I "$CODE/scripts/projcfg.py" show "$name" 2>/dev/null | sed -n '1p')
  [ "$apply" = 1 ] || { [ -t 0 ] && [ "${UNIGENT_NONINTERACTIVE:-0}" != 1 ] && { printf '  Save this to the %s? [y/N] ' "$store"; read -r ans || ans=n; case "$ans" in [yY]*) apply=1 ;; esac; }; }
  if [ "$apply" = 1 ]; then
    local targs=(); [ -z "$tcmd" ] || targs=(--test "$tcmd")
    pyx -I "$CODE/scripts/projcfg.py" write "$name" --store "$store" "$@" ${targs[@]+"${targs[@]}"} | sed 's/^/  /'
  else
    echo "  nothing saved ($cur). To accept as shown: unigent onboard --setup $name --apply   (edit with --setup-cmd '<cmd>' / --test-cmd '<cmd>'; share with the team: --store project)"
  fi
}

register() { # register <name> <path> <group> <tool> <gi> <dormant> [<base>]
  local name=$1 p=$2 group=$3 tool=$4 gi=$5 dormant=$6 base=${7:-} status=idle
  [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "project name '$name': lowercase letters, digits and dashes"
  p=$(native_path "$p") || die "path does not exist: $2"
  case "$p/" in "$(native_path "$UNIGENT")"/*) die "keep projects outside unigent: it would load the orchestrator's CLAUDE.md" ;; esac
  [ -z "$group" ] || [ -d "$UNIGENT/groups/$group" ] || die "group '$group' does not exist under groups/"
  if [ -n "$(nested_repos "$p")" ]; then
    die "$p is a folder holding git repos; register each repo as its own project (they still load this folder's CLAUDE.md): $(nested_repos "$p" | xargs -n1 basename | paste -sd' ' -)"
  fi
  if [ "$dormant" = 1 ] || ! has_rules "$p"; then status=dormant; fi
  ensure_ignored "$p" "$gi"
  reg add "$name" "$p" "$group" "$tool" "$status"
  if git -C "$p" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    m="$(cd "$p" && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent"; mkdir -p "$m"; [ -f "$m/onboarded" ] || date +%s > "$m/onboarded"
  fi
  echo "registered $name ($status) -> $p"
  propose_base "$name" "$p" "$base"
  if [ "$status" = idle ]; then propose_setup "$name" home 0 ""; fi
  is_trusted "$p" || echo "  not trusted yet: run \`claude\` in $p once and accept the trust prompt before its first task"
  if [ "$status" = idle ]; then wire_group "$name"; fi
}

case "${1:-}" in
  --gitignore-only)
    ensure_ignored "$(reg get "$2" Path)" 1; exit 0 ;;

  --set-group)
    [ $# -eq 3 ] || die "usage: onboard.sh --set-group <project> <group|->"
    [ "$3" = "-" ] || [ -d "$UNIGENT/groups/$3" ] || die "group '$3' does not exist under groups/"
    reg set "$2" "Group=$3"
    if [ "$3" = "-" ]; then
      f="$(reg get "$2" Path)/CLAUDE.local.md"
      if [ -f "$f" ]; then
        pyx -I -c 'import sys;f=sys.argv[1];open(f,"w").write("\n".join(l for l in open(f).read().splitlines() if not (l.startswith("@") and "/unigent/groups/" in l))+"\n")' "$f"
      fi
      echo "$2 has no group now"
    elif [ "$(reg get "$2" Status)" != dormant ]; then
      wire_group "$2"
    fi
    exit 0 ;;

  --split)
    # --split <project> [--gitignore]: replace a registered folder that holds git repos by one project per repo,
    # named <project>-<repo>, same group. The folder's own CLAUDE.md keeps loading for sessions in each repo.
    NAME=${2:?usage: onboard.sh --split <project>}; GI=0; [ "${3:-}" = --gitignore ] && GI=1
    P=$(reg get "$NAME" Path); G=$(reg get "$NAME" Group); [ "$G" = "-" ] && G=""
    REPOS=$(nested_repos "$P"); [ -n "$REPOS" ] || die "$NAME holds no git repos"
    [ -z "$(running_sessions | awk -F'\t' '{print $4}' | grep -iF "$P")" ] || die "a session is running in $P; split when none is"
    reg rm "$NAME"
    while read -r R; do
      ( register "$NAME-$(basename "$R" | tr '[:upper:]_. ' '[:lower:]---')" "$R" "$G" claude "$GI" 0 ) || echo "  skipped $R"
    done <<< "$REPOS"
    echo "split $NAME into its repos. Cross-repo features: dispatch one task per repo (backend first; point the next brief at the first task's handoff)."
    exit 0 ;;

  --activate)
    NAME=${2:?usage: onboard.sh --activate <project> [--gitignore]}; GI=0; [ "${3:-}" = --gitignore ] && GI=1
    P=$(reg get "$NAME" Path)
    has_rules "$P" || die "$NAME has no CLAUDE.md, AGENTS.md or CLAUDE.local.md yet. Write one first: unigent dispatch $NAME L1 <brief> --bootstrap (--local for a git-ignored CLAUDE.local.md)"
    ensure_ignored "$P" "$GI"
    reg set "$NAME" Status=idle
    TID=$(reg get "$NAME" "Task ID" || echo -)
    if [ "$TID" != "-" ] && [ -f "$(task_home "$P" "$TID")/local-guide" ]; then echo activated >> "$(task_home "$P" "$TID")/local-guide"; fi
    wire_group "$NAME"
    echo "activated $NAME"
    exit 0 ;;

  --setup)
    NAME=${2:?usage: onboard.sh --setup <project> [--store home|project] [--setup-cmd C]... [--test-cmd C] [--apply]}; shift 2
    STORE=home APPLY=0 TEST_CMD="" RUNNER="" SC=()
    while [ $# -gt 0 ]; do
      case $1 in
        --store) STORE=${2:?--store takes home or project}; shift 2 ;;
        --setup-cmd) SC+=(--setup "${2:?--setup-cmd needs a command}"); shift 2 ;;
        --test-cmd) TEST_CMD=${2:?--test-cmd needs a command}; shift 2 ;;
        --runner) RUNNER=${2:?--runner needs a name}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        *) die "unknown option: $1" ;;
      esac
    done
    [ -z "$RUNNER" ] || SC+=(--runner "$RUNNER")
    propose_setup "$NAME" "$STORE" "$APPLY" "$TEST_CMD" ${SC[@]+"${SC[@]}"}
    exit 0 ;;

  --pick)
    SEL=${2:?usage: onboard.sh --pick <selection> [--gitignore] [--dormant]}; shift 2
    GI=0 DORMANT=0
    for a in "$@"; do case $a in --gitignore) GI=1 ;; --dormant) DORMANT=1 ;; *) die "unknown option: $a" ;; esac; done
    pyx -I "$CODE/scripts/discover.py" --json | pyx -I -c '
import json, sys
items, sel = json.load(sys.stdin), sys.argv[1].strip()
if sel == "all": pick = items
elif sel == "ready": pick = [x for x in items if x["rules"] and x["trusted"]]
elif sel.startswith("recent:"): pick = items[: int(sel.split(":")[1])]
else:
    want = [w.strip() for w in sel.split(",") if w.strip()]
    pick = []
    for w in want:
        m = [x for x in items if str(x["n"]) == w or x["name"] == w]
        if not m: sys.exit(f"no unregistered candidate matches {w!r}; see scripts/discover.py")
        pick += m
for x in pick: print(x["name"] + "\t" + x["path"])' "$SEL" > "$UNIGENT/.pick.tmp" || { rm -f "$UNIGENT/.pick.tmp"; exit 1; }
    N=0
    while IFS=$'\t' read -r NAME P; do
      ( register "$NAME" "$P" "" claude "$GI" "$DORMANT" ) || echo "  skipped $NAME"
      N=$((N + 1))
    done < "$UNIGENT/.pick.tmp"
    rm -f "$UNIGENT/.pick.tmp"
    echo "picked $N project(s). Dormant ones are prepared on first use (onboard.sh --activate)."
    exit 0 ;;
esac

[ $# -ge 2 ] || { sed -n '2,15p' "$0"; exit 1; }
NAME=$1 P=$2; shift 2
GROUP="" TOOL=claude GI=0 DORMANT=0 BASE_SET=""
while [ $# -gt 0 ]; do
  case $1 in
    --group) GROUP=$2; shift 2 ;;
    --tool) TOOL=$2; shift 2 ;;
    --gitignore) GI=1; shift ;;
    --dormant) DORMANT=1; shift ;;
    --base) BASE_SET=$2; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done
register "$NAME" "$P" "$GROUP" "$TOOL" "$GI" "$DORMANT" "$BASE_SET"
