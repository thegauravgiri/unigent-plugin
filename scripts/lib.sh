# Shared helpers for unigent scripts. Source it; do not run it.
# Every `claude` CLI call lives in these scripts, so a change in the research-preview CLI is fixed in one place.

# CODE: the plugin (scripts, templates), found through any symlink. UNIGENT: the owner's private home
# (registry, ledger, briefs, knowledge, history), from $UNIGENT_HOME or ~/.config/unigent/home.
CODE="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && cd .. && pwd)"
UNIGENT="${UNIGENT_HOME:-$(cat "$HOME/.config/unigent/home" 2>/dev/null || true)}"
if [ -z "$UNIGENT" ] || [ ! -f "$UNIGENT/registry.md" ]; then
  if [ "${UNIGENT_SETUP:-0}" != 1 ]; then echo "unigent: no home folder set up yet; run /unigent:setup" >&2; exit 1; fi
fi

reg() { python3 -I "$CODE/scripts/reg.py" "$@"; }
die() { echo "unigent: $*" >&2; exit 1; }
today() { date +%Y-%m-%d; }

# ledger <task-id> <project> <level> <model> <event> <outcome>
ledger() {
  printf '| %s | %s | %s | %s | %s | %s | %s | %s |\n' "$(today)" "$(date +%H:%M)" "$@" >> "$UNIGENT/ledger.md"
}

# A background session whose process is idle but whose state still says "working" has finished its last
# turn; the CLI just never updated the state. Report it as "done" so status, caps and cleanup agree.
agents_json() {
  { claude agents --json "$@" 2>/dev/null || echo '[]'; } | python3 -I -c '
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

# Background sessions that are working or waiting for input: "<id> <name> <cwd>" per line.
running_sessions() {
  agents_json | python3 -I -c '
import json, sys
for s in json.load(sys.stdin):
    if s.get("kind") == "background" and s.get("state") in ("working", "blocked"):
        print(s.get("id", ""), s.get("name", ""), s.get("cwd", ""), s.get("state"))'
}

# state_of <short-id>: the session state from `claude agents` (working, blocked, stopped, …), or "unknown".
state_of() {
  agents_json --all | python3 -I -c '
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
  agents_json --all | python3 -I -c '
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
  python3 -I - "$1" <<'PY'
import json, os, subprocess, sys
p = os.path.realpath(sys.argv[1])
try:
    proj = json.load(open(os.path.expanduser("~/.claude.json"))).get("projects", {})
except Exception:
    sys.exit(0)  # cannot tell: let claude decide
def ok(x): return proj.get(x, {}).get("hasTrustDialogAccepted") is True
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

# nested_repos <path>: git repositories directly inside (or one level below) a folder that is not itself in
# a repo, one per line. Such a folder is a workspace, not a project: a session there would edit each repo
# in place with no worktree, branch or commit, so each repo is registered as its own project instead.
nested_repos() {
  git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1 && return 0
  find "$1" -mindepth 2 -maxdepth 3 -name .git -not -path '*/node_modules/*' 2>/dev/null | sed 's#/\.git$##' | sort
}

# has_rules <path>: the project has a CLAUDE.md or AGENTS.md, either its own or in the folder directly above
# when that folder is not a repo (a workspace such as app/ holding backend/ and frontend/). Claude Code
# loads parent folders' CLAUDE.md at launch, so that counts.
has_rules() {
  local p=$1 up; up=$(dirname "$p")
  [ -f "$p/CLAUDE.md" ] || [ -f "$p/AGENTS.md" ] && return 0
  [ -d "$up/.git" ] && return 1
  [ -f "$up/CLAUDE.md" ] || [ -f "$up/AGENTS.md" ]
}

# session_args <level>: sets the array SESSION_ARGS with the settings every unigent session runs with.
# Idle-burn and subagent limits (T14): no prompt suggestions, away summaries, goal check-ins or auto-continue
# at the usage limit; messages from other sessions are held; subagents cannot spawn subagents; no co-author
# trailer. Subagents: none at L0/L1, one at L2, three at L3, and only the unigent roles (T10).
session_args() {
  local n=0
  case "$1" in L2) n=1 ;; L3) n=3 ;; esac
  SESSION_ARGS=(--settings "{\"env\":{\"CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS\":\"$((n > 0 ? n : 1))\",\"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH\":\"1\",\"CLAUDE_CODE_GOAL_CHECKIN_MINUTES\":\"0\"},\"promptSuggestionEnabled\":false,\"awaySummaryEnabled\":false,\"autoContinueAtUsageLimit\":false,\"crossSessionInbound\":\"hold\",\"includeCoAuthoredBy\":false}")
  if [ $n = 0 ]; then
    SESSION_ARGS+=(--disallowedTools Agent)
  else
    SESSION_ARGS+=(--disallowedTools "Agent(general-purpose)" "Agent(Explore)" "Agent(Plan)" "Agent(fork)" "Agent(claude)" "Agent(statusline-setup)" "Agent(claude-code-guide)" "Agent(web-fetch)")
  fi
}
