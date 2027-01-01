# Shared helpers for unigent scripts. Source it; do not run it.
# Task sessions run on an agent tool behind one interface, scripts/adapters/<tool>.sh: every `claude` and `agy`
# call for them goes through it, so a change in one CLI is fixed in one place.

# CODE: the plugin (scripts, templates), found through any symlink. UNIGENT: the owner's private home
# (registry, ledger, briefs, knowledge, history), from $UNIGENT_HOME or ~/.config/unigent/home.
CODE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && cd .. && pwd)"
UNIGENT="${UNIGENT_HOME:-$(cat "$HOME/.config/unigent/home" 2>/dev/null || true)}"
if [ -z "$UNIGENT" ] || [ ! -f "$UNIGENT/registry.md" ]; then
  if [ "${UNIGENT_SETUP:-0}" != 1 ]; then echo "unigent: no home folder set up yet; run /unigent:setup" >&2; exit 1; fi
fi

. "$CODE/scripts/py.sh"
reg() { pyx -I "$CODE/scripts/reg.py" "$@"; }
die() { echo "unigent: $*" >&2; exit 1; }
# native_path <path>: absolute path in a form both bash and Python understand. On Windows (Git Bash)
# /c/Users/x becomes C:/Users/x; elsewhere it is the resolved path.
native_path() {
  local p; p=$(cd "$1" 2>/dev/null && pwd -P) || return 1
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$p"; else printf '%s\n' "$p"; fi
}
today() { date +%Y-%m-%d; }

# ledger <task-id> <project> <level> <model> <event> <outcome>
ledger() {
  printf '| %s | %s | %s | %s | %s | %s | %s | %s |\n' "$(today)" "$(date +%H:%M)" "$@" >> "$UNIGENT/ledger.md"
}

# A background session whose process is idle but whose state still says "working" has finished its last
# turn; the CLI just never updated the state. Report it as "done" so status, caps and cleanup agree.
agents_json() { { agents_raw "$@" 2>/dev/null || echo '[]'; } | normalize_agents; }

TOOLS="claude agy"
# adapter <tool> <verb> [args]: run one verb of a tool's adapter.
adapter() {
  local t=$1 verb=$2; shift 2
  case " $TOOLS " in *" $t "*) ;; *) die "the tool '$t' is not supported (supported: ${TOOLS// /, })" ;; esac
  ( . "$CODE/scripts/adapters/$t.sh"; "adapter_$verb" "$@" )
}
# tool_of <short session id>: which tool that session runs on.
tool_of() { if [ -f "$UNIGENT/.unigent/agy/$1.json" ]; then echo agy; else echo claude; fi; }
agent_stop() { adapter "$(tool_of "$1")" stop "$1"; }
# agents_raw [--all]: every tool's sessions, in the shape of `claude agents --json`. When claude does not answer,
# neither does this: a listing without its sessions would read as "they are all gone".
agents_raw() {
  local out rc=0 f
  out=$(adapter claude list "$@" 2>/dev/null) || rc=$?
  if [ $rc = 0 ]; then
    for f in "$UNIGENT"/.unigent/agy/*.json; do
      [ -f "$f" ] || continue
      printf '%s' "$out" | pyx -I "$CODE/scripts/agy.py" merge "$@"
      return 0
    done
  fi
  printf '%s\n' "$out"
  return $rc
}

# agy_launch <name> <cwd> <task dir> <budget-min> <model> <effort> <conversation|-> <project>, the prompt on stdin:
# starts (or continues) an agy run and prints its short session id.
agy_launch() {
  local spec rc=0 shared records=""
  spec=$(mktemp "${TMPDIR:-/tmp}/unigent-agy.XXXXXX")
  shared=$(work_branch "$8")
  if records_local "$8"; then records=1; fi
  exclude_line "$2" '**/.agents/plugins/unigent-guard/' 'agy guard'
  pyx -I -c '
import json, sys
out, name, cwd, task_dir, budget, model, effort, conv, shared, records = sys.argv[1:]
json.dump({"name": name, "cwd": cwd, "task_dir": task_dir, "budget": budget, "model": model, "effort": effort,
           "conversation": "" if conv == "-" else conv, "shared": shared, "records_local": bool(records),
           "prompt": sys.stdin.buffer.read().decode("utf-8", "replace")}, open(out, "w"))
' "$spec" "$1" "$(native_path "$2")" "$3" "$4" "$5" "$6" "$7" "$shared" "$records"
  adapter agy start "$spec" || rc=$?
  rm -f "$spec"
  return $rc
}

# retire_result <task home> [worktree] <task id>: an earlier turn's result.md must not be read as this one's.
retire_result() {
  local d
  for d in "$1" ${2:+"$2/.agent/tasks/$3"}; do
    if [ -f "$d/result.md" ]; then mv -f "$d/result.md" "$d/result-previous.md"; fi
  done
}
normalize_agents() {
  pyx -I -c '
import json, sys
try:
    data = json.load(sys.stdin)
except ValueError:
    data = []
for s in data:
    if s.get("kind") == "background" and s.get("state") == "working" and s.get("status") == "idle":
        s["state"] = "done"
print(json.dumps(data))'
}

# Background sessions that are working or waiting for input, one per line, tab-separated:
# <id> <state> <name> <cwd>  (names and folders may contain spaces)
running_sessions() {
  agents_json | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("kind") == "background" and s.get("state") in ("working", "blocked"):
        print("\t".join([s.get("id", ""), s.get("state", ""), s.get("name", ""), s.get("cwd", "")]))'
}

# task_sessions: the same lines for unigent's own task sessions only (named <project>-<task>-L<n>), used for
# the caps. The orchestrator can itself run in the background, in the unigent home, and the owner has sessions
# of their own: neither takes a slot. A process waiting on a prompt counts as blocked, whatever its state says.
task_sessions() {
  # A paused session takes no slot, even if it still shows. Neither does one the registry calls idle (its result is
  # in; it only lingers, idle, until cleanup): it would otherwise hold a slot for hours.
  local paused; paused=$(reg records | awk -F'\t' '$3 == "paused" || $3 == "idle" {print $4}')
  agents_json | pyx -I -c '
import json, os, re, sys
home = os.path.realpath(sys.argv[1])
paused = set(sys.argv[2].split())
for s in json.load(sys.stdin):
    cwd, state = s.get("cwd", ""), s.get("state", "")
    if s.get("kind") != "background" or state not in ("working", "blocked") or s.get("id") in paused:
        continue
    real = os.path.realpath(cwd or "/")
    if not re.search(r"-L[0-3]$", s.get("name", "")) or real == home or real.startswith(home + os.sep):
        continue
    if state == "working" and s.get("status") == "waiting":
        state = "blocked"
    print("\t".join([s.get("id", ""), state, s.get("name", ""), cwd]))' "$UNIGENT" "$paused"
}

# state_of <short-id>: the session state from `claude agents` (working, blocked, stopped, …), or "unknown".
state_of() {
  agents_json --all | pyx -I -c '
import json, sys
sid = sys.argv[1]
for s in json.load(sys.stdin):
    if s.get("id") == sid or s.get("sessionId", "").startswith(sid):
        print(s.get("state", "unknown")); break
else:
    print("unknown")' "$1"
}

# full_session_id <short-id>
full_session_id() {
  agents_json --all | pyx -I -c '
import json, sys
sid = sys.argv[1]
for s in json.load(sys.stdin):
    if s.get("id") == sid or s.get("sessionId", "").startswith(sid):
        print(s.get("sessionId", "")); break' "$1"
}

# Defaults per level: model effort budget-minutes
level_defaults() {
  case "$1" in
    L0) echo "haiku low 10" ;;
    L1) echo "sonnet medium 30" ;;
    L2) echo "sonnet medium 45" ;;
    L3) echo "opus high 90" ;;
    *) return 1 ;;
  esac
}

# is_trusted <path>: whether Claude Code's workspace trust was accepted for this folder. A git repo needs its
# own acceptance (a trusted parent folder is not enough); a plain folder inherits a trusted ancestor's.
# Read-only; trust is only ever granted by the owner running `claude` there once.
is_trusted() {
  pyx -I - "$1" <<'PY'
import json, os, subprocess, sys
norm = lambda x: os.path.normcase(os.path.realpath(x)).replace("\\", "/")
p = os.path.realpath(sys.argv[1])
try:
    raw = json.load(open(os.path.expanduser("~/.claude.json"))).get("projects", {})
except Exception:
    sys.exit(0)  # cannot tell: let claude decide
proj = {norm(k): v for k, v in raw.items()}
def ok(x): return proj.get(norm(x), {}).get("hasTrustDialogAccepted") is True
top = subprocess.run(["git", "-C", p, "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip()
if top:
    top = os.path.realpath(top)
    sys.exit(0 if ok(top) or ok(p) else 1)
while True:
    if ok(p): sys.exit(0)
    n = os.path.dirname(p)
    if n == p: sys.exit(1)
    p = n
PY
}

# task_home <project-path> <task-id>: where dispatch puts a task's inputs (brief, context) and where results
# are collected for status. In a git repo: <clone's git common dir>/unigent/tasks/<id> (never tracked, shared
# by worktrees, so the owner's working copy stays clean; sessions commit their own copy under .agent/tasks/).
# Otherwise: <project>/.agent/tasks/<id>.
task_home() {
  if git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "$(cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent/tasks/$2"
  else
    echo "$1/.agent/tasks/$2"
  fi
}

# Records (opt-out per project: `unigent reg set <project> Records local`): task records stay on the owner's
# machine instead of being committed with the work, for a repository other people share.
records_local() { [ "$(reg get "$1" Records 2>/dev/null || true)" = local ]; }

exclude_file() { # exclude_file <path>: the clone's shared info/exclude
  local top; top=$(git -C "$1" rev-parse --show-toplevel)
  echo "$(cd "$top" && cd "$(git rev-parse --git-common-dir)" && pwd -P)/info/exclude"
}

# records_exclude <path> <on:0|1>: with Records local, .agent/ is hidden through info/exclude (never .gitignore).
# Back on commit, only the entry unigent marked is removed, or sessions could not add their task folder.
records_exclude() {
  local ex mark="# unigent: Records local"
  ex=$(exclude_file "$1") || return 0
  if [ "$2" = 1 ]; then
    grep -qxF "$mark" "$ex" 2>/dev/null && return 0
    mkdir -p "$(dirname "$ex")"
    if [ -s "$ex" ] && [ -n "$(tail -c1 "$ex")" ]; then echo >> "$ex"; fi
    printf '%s\n.agent/\n' "$mark" >> "$ex"
  elif grep -qxF "$mark" "$ex" 2>/dev/null; then
    awk -v m="$mark" '$0 == m {skip=1; next} skip && $0 == ".agent/" {skip=0; next} {skip=0; print}' "$ex" > "$ex.tmp" && mv "$ex.tmp" "$ex"
  fi
}

# exclude_line <path> <pattern> <what>: hide a pattern through the clone's info/exclude, once.
exclude_line() {
  local ex
  ex=$(exclude_file "$1") || return 0
  grep -qxF "$2" "$ex" 2>/dev/null && return 0
  mkdir -p "$(dirname "$ex")"
  if [ -s "$ex" ] && [ -n "$(tail -c1 "$ex")" ]; then echo >> "$ex"; fi
  printf '# unigent: %s\n%s\n' "$3" "$2" >> "$ex"
}

# proof_exclude <path>: capture files (.agent/tasks/<id>/proof/) are never committed, in either Records mode.
proof_exclude() {
  local ex line='**/.agent/tasks/*/proof/'
  ex=$(exclude_file "$1") || return 0
  grep -qxF "$line" "$ex" 2>/dev/null && return 0
  mkdir -p "$(dirname "$ex")"
  if [ -s "$ex" ] && [ -n "$(tail -c1 "$ex")" ]; then echo >> "$ex"; fi
  printf '# unigent: proof of output\n%s\n' "$line" >> "$ex"
}

# nested_repos <path>: git repositories directly inside (or one level below) a folder that is not itself in
# a repo, one per line. Such a folder is a workspace, not a project: a session there would edit each repo
# in place with no worktree, branch or commit, so each repo is registered as its own project instead.
nested_repos() {
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1 && return 0
  find "$1" -mindepth 2 -maxdepth 3 -name .git -not -path '*/node_modules/*' 2>/dev/null | sed 's#/\.git$##' | sort
}

# has_rules <path>: the project has a CLAUDE.md, AGENTS.md or CLAUDE.local.md, either its own or in the folder
# directly above when that folder is not a repo (a workspace such as app/ holding backend/ and frontend/). Claude
# Code loads parent folders' files at launch, so that counts, also for a session in a worktree under the project.
has_rules() {
  local p=$1 up; up=$(dirname "$p")
  rules_in "$p" && return 0
  [ -d "$up/.git" ] && return 1
  rules_in "$up"
}

rules_in() { [ -f "$1/CLAUDE.md" ] || [ -f "$1/AGENTS.md" ] || local_rules "$1"; }

# local_rules <folder>: its CLAUDE.local.md says something of its own. Unigent writes a group's @import there
# itself, so a file holding only that line is not the project's rules.
local_rules() {
  [ -f "$1/CLAUDE.local.md" ] && tr -d '\r' < "$1/CLAUDE.local.md" | grep -qvE '^[[:space:]]*$|^@.*/groups/[^/]+/CLAUDE\.md$'
}

# local_only_rules <path>: when CLAUDE.local.md is the only rules file has_rules found, print its path.
local_only_rules() {
  local d up; up=$(dirname "$1")
  [ -d "$up/.git" ] && up=$1
  for d in "$1" "$up"; do if [ -f "$d/CLAUDE.md" ] || [ -f "$d/AGENTS.md" ]; then return 0; fi; done
  for d in "$1" "$up"; do if local_rules "$d"; then echo "$d/CLAUDE.local.md"; return 0; fi; done
}

# local_guide_exclude <path>: hide the project's CLAUDE.local.md through info/exclude, so it is never committed.
local_guide_exclude() {
  local ex rel line=/CLAUDE.local.md
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  rel=$(git -C "$1" rev-parse --show-prefix)
  ex=$(exclude_file "$1") || return 0
  line="/${rel}CLAUDE.local.md"
  grep -qxF "$line" "$ex" 2>/dev/null && return 0
  mkdir -p "$(dirname "$ex")"
  if [ -s "$ex" ] && [ -n "$(tail -c1 "$ex")" ]; then echo >> "$ex"; fi
  printf '# unigent: local guide\n%s\n' "$line" >> "$ex"
  # worktrees under the project: the session writes its copy at the worktree's root
  grep -qxF "**/.claude/worktrees/*/${rel}CLAUDE.local.md" "$ex" || echo "**/.claude/worktrees/*/${rel}CLAUDE.local.md" >> "$ex"
}

# default_branch <repo>: the local default branch: the one origin/HEAD names if it exists locally, else main,
# else master, else the checked-out branch. Empty when the repo has no commits. Task branches must start here,
# not from origin's copy, which can be behind the local one.
default_branch() {
  local b c
  b=$(git -C "$1" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true); b=${b#origin/}
  for c in "$b" main master; do
    if [ -n "$c" ] && git -C "$1" show-ref --verify --quiet "refs/heads/$c"; then echo "$c"; return 0; fi
  done
  b=$(git -C "$1" rev-parse --abbrev-ref HEAD 2>/dev/null || true)
  [ "$b" = HEAD ] || echo "$b"
}

# base_branch <project> <repo>: the project's target ("base") branch, the one task branches start from and are
# merged into: the registry's Base column, or when that is unset ("-") the remote's default branch (today's behaviour).
base_branch() {
  local b; b=$(reg get "$1" Base 2>/dev/null || true)
  if [ -n "$b" ] && [ "$b" != "-" ]; then echo "$b"; else default_branch "$2"; fi
}

# The shared working branch (opt-in per project: `unigent reg set <project> Work <branch>`): every task of the
# project commits on that one branch, in one persistent worktree under .claude/worktrees/.
work_branch() { local b; b=$(reg get "$1" Work 2>/dev/null || true); [ "$b" = "-" ] || printf '%s' "$b"; }

# branch_checkout <repo> <branch>: the worktree that has the branch checked out, or nothing.
branch_checkout() {
  git -C "$1" worktree list --porcelain | awk -v b="branch refs/heads/$2" '/^worktree /{p=substr($0, 10)} $0 == b {print p; exit}'
}

# shared_worktree <repo> <branch>: where the shared branch's worktree is, or would be created. A linked worktree
# under .claude/worktrees that already has the branch is reused; the main checkout never is (tasks would edit the
# owner's working copy). Dies, saying what to do, when the branch cannot have a worktree of its own.
shared_worktree() {
  local main co want
  main=$(git -C "$1" worktree list --porcelain | sed -n '1s/^worktree //p')
  co=$(branch_checkout "$1" "$2")
  want="$main/.claude/worktrees/work-$(printf '%s' "$2" | tr '/' '-')"
  if [ -n "$co" ] && [ -d "$co" ]; then
    [ "$co" != "$main" ] || die "the shared working branch $2 is checked out in the project folder $main. Switch that folder to another branch (git -C \"$main\" switch <base>), then try again."
    case "$co" in "$main"/.claude/worktrees/*) echo "$co"; return 0 ;; esac
    die "the shared working branch $2 is checked out in $co, outside .claude/worktrees. Remove that worktree (git worktree remove) and try again."
  fi
  [ ! -e "$want" ] || die "$want exists but does not have branch $2 checked out. Check what is in it, then remove it (git worktree unlock and remove) or switch it back to $2."
  echo "$want"
}

# lock_worktree <path>: a locked worktree is not removed by `claude rm`, Claude Code's own sweep or a plain
# `git worktree remove`. Already locked is fine.
lock_worktree() { git -C "$1" worktree lock --reason "unigent shared working branch" "$1" >/dev/null 2>&1 || true; }

# make_shared_worktree <repo> <branch> <start> <path>: create the worktree (and the branch, from <start>, when it
# does not exist yet) if needed, and lock it.
make_shared_worktree() {
  if [ ! -d "$4" ]; then
    git -C "$1" worktree prune
    if git -C "$1" show-ref --verify --quiet "refs/heads/$2"; then git -C "$1" worktree add -q "$4" "$2" >&2 || return 1
    else git -C "$1" worktree add -q --no-track -b "$2" "$4" "$3" >&2 || return 1; fi
  fi
  lock_worktree "$4"
}

# base_ref <repo> <base>: what "merged" is measured against: origin/<base> when the remote has it, else the
# local <base> (a repo with no remote), else nothing.
base_ref() {
  if git -C "$1" show-ref --verify --quiet "refs/remotes/origin/$2"; then echo "origin/$2"
  elif git -C "$1" show-ref --verify --quiet "refs/heads/$2"; then echo "$2"; fi
}

# detect_base <repo>: prints "<branch> <reason>" when a dev/develop-style branch exists on the remote and recent
# merge commits (last 180 days, first-parent) target it, so it is worth proposing over the remote's default
# branch. Prints nothing otherwise. Reads local remote-tracking refs only; no network.
detect_base() {
  local def c n
  def=$(git -C "$1" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true); def=${def#origin/}
  for c in develop dev development; do
    [ "$c" != "$def" ] && git -C "$1" show-ref --verify --quiet "refs/remotes/origin/$c" || continue
    n=$(git -C "$1" rev-list --merges --first-parent --since=180.days --count "origin/$c" 2>/dev/null || echo 0)
    if [ "${n:-0}" -gt 0 ]; then echo "$c $n recent merge commit$([ "$n" = 1 ] || echo s) on origin/$c (remote default: ${def:-unknown})"; return 0; fi
  done
}

# task_branch <project> <repo>: the project's latest task branch: the local branch the latest result.md names on its
# "Branch:" line, else the task's recorded branch.txt. Dies, saying how to name one, when neither is a local branch.
task_branch() {
  local H cand br=""
  H=$(pyx -I "$CODE/scripts/hooks/hook.py" home "$1" 2>/dev/null || true)
  [ -f "$H/result.md" ] || die "no result.md for $1; name the branch: unigent <push|pr> $1 <branch>"
  for cand in $(grep -m1 -i '^Branch:' "$H/result.md" | tr -c 'A-Za-z0-9/._-' ' '); do
    if git -C "$2" show-ref --verify --quiet "refs/heads/$cand"; then br=$cand; break; fi
  done
  if [ -z "$br" ] && [ -f "$H/branch.txt" ]; then   # the recorded branch, when result.md does not name one
    cand=$(head -1 "$H/branch.txt" | tr -d '\r ')
    git -C "$2" show-ref --verify --quiet "refs/heads/$cand" && br=$cand
  fi
  [ -n "$br" ] || die "could not read a local branch from $H/result.md; name it: unigent <push|pr> $1 <branch>"
  echo "$br"
}

# ahead_of_remote <repo> <branch>: "<count> <remote branch>" when the local branch has commits its upstream
# (or origin/<branch>) lacks; nothing otherwise.
ahead_of_remote() {
  local up n
  up=$(git -C "$1" rev-parse --abbrev-ref --symbolic-full-name "$2@{upstream}" 2>/dev/null || true)
  if [ -z "$up" ] && git -C "$1" show-ref --verify --quiet "refs/remotes/origin/$2"; then up=origin/$2; fi
  [ -n "$up" ] || return 0
  n=$(git -C "$1" rev-list --count "$up..$2" 2>/dev/null || echo 0)
  if [ "${n:-0}" -gt 0 ]; then echo "$n $up"; fi
}

# session_args <level> [<project>] [<brief file>...]: sets the array SESSION_ARGS with the settings every unigent session runs with.
# - Idle-burn limits: no prompt suggestions, away summaries, goal check-ins or auto-continue at the usage
#   limit; subagents cannot spawn subagents; no co-author trailer. Messages from the owner's other sessions are
#   accepted, so the orchestrator can answer a waiting session in place (SendMessage) without restarting it.
# - A PreToolUse guard (hooks/guard.py) that denies force pushes and pushes to shared branches, the project's
#   shared working branch included.
# - worktree.baseRef=head: a task worktree is cut from the local HEAD, not from origin's default branch, which
#   can be behind unpushed local commits (the prompt also makes the session check this).
# - No AskUserQuestion: nobody watches a background terminal; questions end the turn instead (rule 6b).
# - Subagents: none at L0/L1, one at L2, three at L3, and only the unigent roles.
# - Smaller context, to save tokens: compact at 250k, keep 12000 characters of a command's output in context (the
#   rest goes to a file the session can read), and turn Claude Code's bundled skills off, except one a brief
#   names. Plugin, user and project skills stay. Not disableBundledSkills, and workflow-authoring stays on:
#   without that skill its whole text moves into a tool's description, which costs more than all the others save.
session_args() {
  local n=0 work="" local_records="" level=$1 project=${2:-}
  shift; [ $# -eq 0 ] || shift   # what is left: the brief files
  case "$level" in L2) n=1 ;; L3) n=3 ;; esac
  [ -z "$project" ] || work=$(work_branch "$project")
  if [ -n "$project" ] && records_local "$project"; then local_records=1; fi
  local settings
  settings=$(pyx -I -c '
import json, re, sys
n, guard = int(sys.argv[1]), sys.argv[2]
cmd = "bash \"" + guard + "\""
if sys.argv[3]:
    cmd += " \"--shared=" + sys.argv[3] + "\""   # reg.py limits branch names to safe characters
if sys.argv[4]:
    cmd += " --records-local"
# Claude Code 2.1.358 bundled skills but workflow-authoring (see above). A newer one stays on until added here.
bundled = ("batch claude-api claude-approvals claude-in-chrome code-review dataviz debug deep-research design-sync "
           "eval-builder fewer-permission-prompts init keybindings-help loop plugin-authoring run run-skill-generator "
           "schedule security-review ship simplify steward update-config verify").split()
text = ""
for f in sys.argv[5:]:
    try:
        text += open(f, encoding="utf-8", errors="replace").read() + "\n"
    except OSError:
        pass
def named(s):
    e = re.escape(s)
    # a name with a hyphen (or dataviz) is unmistakable; an everyday word needs to be written as a skill
    if ("-" in s or s == "dataviz") and re.search(r"(?<![\w-])" + e + r"(?![\w-])", text):
        return True
    return bool(re.search(r"(?<![\w./-])/" + e + r"(?![\w/-])|(?<![\w-])`?" + e + r"`? skill(?![\w-])|(?<![\w-])(?i:skill)(?::[ \t]*`?| +`)/?" + e + r"(?![\w/-])", text))
print(json.dumps({
  "skillOverrides": {s: "off" for s in bundled if not named(s)},
  "autoCompactWindow": 250000, "bashOutputMaxChars": 12000,
  "env": {"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS": str(max(n, 1)), "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "1",
          "CLAUDE_CODE_GOAL_CHECKIN_MINUTES": "0"},
  "promptSuggestionEnabled": False, "awaySummaryEnabled": False, "autoContinueAtUsageLimit": False,
  "crossSessionInbound": "accept", "includeCoAuthoredBy": False,
  "worktree": {"baseRef": "head"},
  "hooks": {"PreToolUse": [{"matcher": "Bash|PowerShell", "hooks": [{"type": "command", "command": cmd, "timeout": 10}]}]},
}))' "$n" "$CODE/scripts/hooks/guard.sh" "$work" "$local_records" "$@")
  SESSION_ARGS=(--settings "$settings")
  if [ $n = 0 ]; then
    SESSION_ARGS+=(--disallowedTools Agent AskUserQuestion)
  else
    SESSION_ARGS+=(--disallowedTools AskUserQuestion "Agent(general-purpose)" "Agent(Explore)" "Agent(Plan)" "Agent(fork)" "Agent(claude)" "Agent(statusline-setup)" "Agent(claude-code-guide)" "Agent(web-fetch)")
  fi
}

# Dispatch slots. The lock is a folder (mkdir is atomic everywhere) holding its owner's pid; a lock or a
# reservation whose process is gone, or that is over 30 minutes old, is left over from a crash and dropped.
SLOT_DIR="$UNIGENT/.unigent/slots" SLOT_LOCKED=0
slot_stale() { # slot_stale <file holding a pid on its first line>
  local pid; pid=$(head -1 "$1" 2>/dev/null | cut -f1)
  [ -n "$(find "$1" -mmin +30 2>/dev/null)" ] && return 0
  [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null
}
slot_lock() {
  local i=0 lock="$SLOT_DIR/lock"
  mkdir -p "$SLOT_DIR"
  while ! mkdir "$lock" 2>/dev/null; do
    # only one waiter at a time may remove a dead owner's lock, or it could remove the next owner's
    if mkdir "$lock.steal" 2>/dev/null; then
      if { [ -f "$lock/pid" ] && slot_stale "$lock/pid"; } || { [ ! -f "$lock/pid" ] && [ -n "$(find "$lock" -maxdepth 0 -mmin +2 2>/dev/null)" ]; }; then rm -rf "$lock"; fi
      rmdir "$lock.steal" 2>/dev/null
    elif [ -n "$(find "$lock.steal" -maxdepth 0 -mmin +2 2>/dev/null)" ]; then rmdir "$lock.steal" 2>/dev/null || true
    fi
    i=$((i+1)); [ $i -lt 300 ] || return 1
    sleep 0.2
  done
  echo $$ > "$lock/pid"; SLOT_LOCKED=1
  trap slot_release EXIT
}
slot_unlock() { if [ "$SLOT_LOCKED" = 1 ]; then rm -rf "$SLOT_DIR/lock"; SLOT_LOCKED=0; fi; }
slot_reserve() { # slot_reserve <project> <level> <session-name|-> <reused session ids>
  mkdir -p "$SLOT_DIR"; printf '%s\t%s\t%s\t%s\t%s\n' "$$" "$1" "$2" "$3" "$4" > "$SLOT_DIR/$$.tmp" && mv -f "$SLOT_DIR/$$.tmp" "$SLOT_DIR/$$.slot"
}
slot_release() { rm -f "$SLOT_DIR/$$.slot"; slot_unlock; }
# slot_reservations: other live dispatches, "<project> TAB <level> TAB <pid> TAB <name> TAB <reused ids>"
slot_reservations() {
  local f
  for f in "$SLOT_DIR"/*.slot; do
    [ -f "$f" ] && [ "$f" != "$SLOT_DIR/$$.slot" ] || continue
    if slot_stale "$f"; then rm -f "$f"; continue; fi
    awk -F'\t' -v OFS='\t' '{print $2, $3, $1, $4, $5}' "$f"
  done
}

# Session reuse is a per-user setting in the home folder: `session-reuse` holds on or off (default on). A finished
# session (result done or failed) is reused at once. `reuse-idle-minutes` is optional: when the owner puts a number
# there, a finished session must have been idle that many minutes first (the older behaviour was 5).
reuse_enabled() { [ "$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/session-reuse" | tr '[:upper:]' '[:lower:]')" != off ]; }
reuse_idle_minutes() { # prints the owner's wait in minutes, or nothing when none is set
  local n; n=$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/reuse-idle-minutes" || true)
  case "$n" in ''|*[!0-9]*) n="" ;; esac
  echo "$n"
}
# Signed approval is a per-user setting in the home folder: `approval` holds signed or off (default off, so
# today's behaviour stays). Signed: a high-risk step needs a record made by the owner's own `unigent approve`.
approval_signed() { [ "$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/approval" | tr '[:upper:]' '[:lower:]')" = signed ]; }
# l3_slots: how many L3 tasks may work at once (home setting `l3-slots`, default 1, at most 2). On different
# projects, or on one project when project-slots allows it. The total working cap still applies.
l3_slots() {
  local n; n=$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/l3-slots" || true)
  case "$n" in 2) echo 2 ;; *) echo 1 ;; esac
}
# max_working: how many task sessions may work at once across projects (home setting `max-working`, default 2,
# at most 4). project_slots: how many on one project (`project-slots`, default 1, at most 3). Any other value
# means the default. Both are the owner's to set.
max_working() {
  local n; n=$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/max-working" || true)
  case "$n" in [1-4]) echo "$n" ;; *) echo 2 ;; esac
}
project_slots() {
  local n; n=$(tr -d '[:space:]' 2>/dev/null < "$UNIGENT/project-slots" || true)
  case "$n" in [1-3]) echo "$n" ;; *) echo 1 ;; esac
}
# slots_ignored <project> <path>: why project-slots cannot apply to this project (it then stays at 1), or
# nothing. Each extra session needs its own task worktree.
slots_ignored() {
  if [ -n "$(work_branch "$1")" ]; then echo "shared working branch, one worktree"
  elif ! git -C "$2" rev-parse --verify -q HEAD >/dev/null 2>&1; then echo "not a git repository with a commit, so no task worktrees"; fi
}
# pick_session <project> <selector> <states>: the session a command acts on. With a selector (session ID, task
# ID or session name), that one. Without: the only session whose status is one of <states>; when there is none,
# the registry's (so messages stay as they were); several is an error that names them, never a guess.
pick_session() {
  local all hit n
  if [ -n "$2" ]; then
    reg sget "$1" "$2" Session || die "$1 has no session or task '$2' (unigent reg sessions $1)"
    return 0
  fi
  all=$(reg sessions "$1")
  hit=$(printf '%s\n' "$all" | awk -F'\t' -v want=" $3 " 'index(want, " " $4 " ")')
  n=$(printf '%s\n' "$hit" | grep -c . || true)
  if [ "$n" -gt 1 ]; then
    die "$1 has $n such sessions; say which one by session or task ID:
$(printf '%s\n' "$hit" | awk -F'\t' '{printf "  %s  %s  %s  %s\n", $1, $2, $3, $4}')"
  elif [ "$n" = 1 ]; then printf '%s\n' "$hit" | cut -f1
  else reg get "$1" Session; fi
}
# many_sessions <project>: success when the project has more than one open session.
many_sessions() { [ "$(reg sessions "$1" | grep -c .)" -gt 1 ]; }

# session_children <short-id>: long-running processes below that session's process (dev servers and the like), which
# stopping the session also stops. Prints "name(pid)" words, nothing when none or when they cannot be seen.
# Only the command name is shown, never arguments. "Long-running" is UNIGENT_CHILD_MIN_SECONDS (default 60).
session_children() {
  local pid
  pid=$(agents_json --all | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1] and s.get("pid"):
        print(s["pid"]); break' "$1" 2>/dev/null) || return 0
  [ -n "$pid" ] || return 0
  ps -A -o pid=,ppid=,etime=,comm= 2>/dev/null | pyx -I -c '
import os, re, sys
root, limit = sys.argv[1], int(sys.argv[2])
rows = {}
for line in sys.stdin:
    f = line.split(None, 3)
    if len(f) == 4: rows[f[0]] = f
def secs(e):
    d = 0
    if "-" in e: d, e = e.split("-", 1)
    p = [int(x) for x in e.split(":") if x.isdigit()]
    while len(p) < 3: p.insert(0, 0)
    return int(d) * 86400 + p[0] * 3600 + p[1] * 60 + p[2]
seen, todo, out = {root}, [root], []
while todo:
    cur = todo.pop()
    for f in rows.values():
        if f[1] == cur and f[0] not in seen:
            seen.add(f[0]); todo.append(f[0])
            if secs(f[2]) >= limit: out.append("%s(%s)" % (os.path.basename(f[3].strip()), f[0]))
print(" ".join(out))' "$pid" "${UNIGENT_CHILD_MIN_SECONDS:-60}" 2>/dev/null || true
}

# session_gone <short-id>: success only when that session is listed but certainly has no process: the listing gives
# no live pid and no process's arguments hold its session id. `claude agents` can list such a stale entry, and
# `claude stop` then fails. Anything that cannot be seen (no listing, no entry, no `ps`) counts as running.
session_gone() {
  local ps_out
  ps_out=$(ps -A -o pid=,args= 2>/dev/null) || return 1
  [ -n "$ps_out" ] || return 1
  # the listing (one line) and the processes go in on stdin: either can be too long for an argument or the
  # environment, and the session's full id must not show in this check's own command line
  { agents_json --all; printf '%s\n' "$ps_out"; } | pyx -I -c '
import json, sys
entry = next((s for s in json.loads(sys.stdin.readline()) if s.get("id") == sys.argv[1]), None)
if not entry or not entry.get("sessionId"):
    sys.exit(1)
pid, full = str(entry.get("pid") or ""), entry["sessionId"]
alive = [f for f in (l.split(None, 1) for l in sys.stdin) if f and (f[0] == pid or (len(f) > 1 and full in f[1]))]
sys.exit(1 if alive else 0)' "$1"
}

# idle_done_session <short-id>: prints "<idle minutes>" when that session is finished but still open: its
# process is alive and idle, and its state is neither working, waiting for input nor stopped. The idle time is
# the age of its transcript; "?" when no transcript is found. Prints nothing otherwise.
idle_done_session() {
  local full t age
  agents_json --all | pyx -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("id") == sys.argv[1]:
        ok = s.get("pid") and s.get("status") == "idle" and s.get("state") not in ("working", "blocked", "failed", "stopped")
        print("yes" if ok else "no"); break
else:
    print("no")' "$1" | grep -qx yes || return 0
  full=$(full_session_id "$1")
  t=$(ls "$HOME"/.claude/projects/*/"$full".jsonl 2>/dev/null | head -1 || true)
  if [ -z "$t" ]; then echo "?"; return 0; fi
  age=$(pyx -c 'import os,sys,time;print(int((time.time()-os.path.getmtime(sys.argv[1]))/60))' "$t") || { echo "?"; return 0; }
  echo "$age"
}

# interim_result <result.md>: success when the watchdog wrote it for a session it stopped. It tells the owner
# what was found; it does not mean the session finished, so status and auto-resume look past it.
interim_result() { grep -q '^Interim: written by the watchdog' "$1" 2>/dev/null; }

# autoresume_pending <project> <session>: success while an auto-resume worker (scripts/autoresume.sh) is waiting
# to retry that session.
autoresume_pending() {
  local f="$UNIGENT/.unigent/autoresume/$1.$2.pid"
  [ -f "$f" ] && kill -0 "$(cat "$f" 2>/dev/null)" 2>/dev/null
}

# use_account <project> <repo> <remote> <dry-run 0|1>: the owner's account preference (<home>/prefs.md, set with
# `unigent prefs`) for push and pr. Silent when there is none. Otherwise it makes sure that account is the active
# one (gh: switches to it; glab, az: checks only) and dies when it cannot, so nothing goes out under another one.
# Sets GIT_AUTH, the git options for this remote's fetch and push.
use_account() {
  GIT_AUTH=()
  [ -f "$UNIGENT/prefs.md" ] || return 0
  local project=$1 dry=$4 fetch push url info kind host cli hit="" want why group user who before="" out v
  fetch=$(git -C "$2" remote get-url "$3"); push=$(git -C "$2" remote get-url --push "$3")
  url=$push; info=$(pyx -I "$CODE/scripts/pr.py" host "$push" x x)
  if ! printf '%s\n' "$info" | grep -q '^host=..'; then url=$fetch; info=$(pyx -I "$CODE/scripts/pr.py" host "$fetch" x x); fi
  kind=$(printf '%s\n' "$info" | sed -n 's/^kind=//p'); host=$(printf '%s\n' "$info" | sed -n 's/^host=//p')
  group=$(reg get "$project" Group)
  case $kind in github) cli=gh ;; azure) cli=az ;; gitlab) cli=glab ;; *) cli="" ;; esac
  if [ -z "$cli" ]; then
    [ ${#host} -ge 2 ] || return 0   # a local path: there is no account to choose
    for cli in gh glab az; do
      hit=$(pyx -I "$CODE/scripts/prefs.py" match "$cli" "$project" "$group" "$fetch" "$push") || exit 1
      [ -z "$hit" ] || die "$project has an account preference ($cli ${hit%%$'\t'*}), but unigent does not know the host '$host', so it cannot check the account. Nothing was pushed. Push it yourself, or remove the preference (unigent prefs)."
    done
    return 0
  fi
  hit=$(pyx -I "$CODE/scripts/prefs.py" match "$cli" "$project" "$group" "$fetch" "$push") || exit 1
  [ -n "$hit" ] || return 0
  IFS=$'\t' read -r want why <<< "$hit"
  if [ "$dry" = 1 ]; then echo "account: would use $cli account $want (preference $why)"; return 0; fi
  command -v "$cli" >/dev/null 2>&1 || die "the preference $why asks for $cli account $want, but $cli is not installed, so the account cannot be checked. Nothing was pushed."
  # a user or password written into the remote URL beats any CLI account
  user=$(printf '%s' "$url" | sed -nE 's#^https?://([^/@]*)@.*#\1#p')
  case $user in
    *:*) die "the remote URL of $project carries its own credentials, so $cli account $want would not be used. Remove them from the URL. Nothing was pushed." ;;
    ?*) [ "$cli" != gh ] || [ "$(lower "$user")" = "$(lower "$want")" ] || die "the remote URL of $project names another user than $want. Remove the user from the URL. Nothing was pushed." ;;
  esac
  case $cli in
    gh)
      case $host in github.com|*.ghe.com) set -- GH_TOKEN GITHUB_TOKEN ;; *) set -- GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN ;; esac
      for v in "$@"; do
        [ -z "${!v:-}" ] || die "$v is set and overrides gh's accounts, so $want cannot be selected. Unset it and retry. Nothing was pushed."
      done
      before=$(gh config get -h "$host" user 2>/dev/null | tr -d '\r' || true)
      if [ "$(lower "$before")" != "$(lower "$want")" ]; then
        out=$(gh auth switch --hostname "$host" --user "$want" 2>&1) || die "cannot switch gh to $want on $host (preference $why): $(printf '%s' "$out" | head -1)
unigent: nothing was pushed. Log that account in (gh auth login --hostname $host), then retry."
      fi
      who=$(gh config get -h "$host" user 2>/dev/null | tr -d '\r' || true)
      [ "$(lower "$who")" = "$(lower "$want")" ] || die "gh's active account on $host is '${who:-unknown}', not $want. Nothing was pushed." ;;
    glab)
      who=$(glab api --hostname "$host" user 2>/dev/null | pyx -I -c 'import json,sys; print(json.load(sys.stdin).get("username",""))' 2>/dev/null | tr -d '\r' || true)
      [ "$(lower "$who")" = "$(lower "$want")" ] || die "glab is signed in to $host as '${who:-nobody}', but the preference $why asks for $want. Run: glab auth login --hostname $host (as $want), then retry. Nothing was pushed." ;;
    az)
      [ -z "${AZURE_DEVOPS_EXT_PAT:-}" ] || die "AZURE_DEVOPS_EXT_PAT is set and overrides the az sign-in, so $want cannot be checked. Unset it and retry. Nothing was pushed."
      who=$(az account show --query user.name -o tsv 2>/dev/null | tr -d '\r' || true)
      [ "$(lower "$who")" = "$(lower "$want")" ] || die "az is signed in as '${who:-nobody}', but the preference $why asks for $want. Run: az login (as $want), then retry. Nothing was pushed." ;;
  esac
  if [ -n "$before" ] && [ "$(lower "$before")" != "$(lower "$want")" ]; then
    echo "account: $cli account $want on $host (preference $why); switched from $before, and it stays active"
  else
    echo "account: $cli account $want (preference $why)"
  fi
  case $url in
    http://*|https://*)
      if [ "$cli" = gh ]; then GIT_AUTH=(-c credential.helper= -c 'credential.helper=!gh auth git-credential')
      else echo "note: git itself signs in with its own stored credentials over HTTPS; $cli does not control which"; fi ;;
    *) [ ${#host} -lt 2 ] || echo "note: git reaches $host over SSH, so the push uses your SSH key, not the $cli account; check that the key belongs to $want" ;;
  esac
}
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
