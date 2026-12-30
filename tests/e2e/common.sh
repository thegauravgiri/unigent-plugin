# Shared by every part of the end-to-end suite (sourced, never run): the checks, the stubs and the fixture
# projects. Each part runs with its own HOME, UNIGENT_HOME and temp folder, which tests/e2e.sh sets.
set -u
export UNIGENT_NOTIFY=off   # tests never send real desktop notifications
export UNIGENT_STATUS_WAIT=60   # status waits for its background jobs, so checks see their output; the timing checks set their own
E2T=$TMPDIR
P=${UNIGENT_PLUGIN:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}; U="$P/bin/unigent"; pass=0; fail=0
ok()  { echo "PASS $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
check() { if eval "$2" >$E2T/out 2>&1; then ok "$1"; else bad "$1"; sed 's/^/     /' $E2T/out | head -8; fi; }

# a part's own checks that need the real claude on PATH
[ -z "${BEFORE_STUBS:-}" ] || . "$BEFORE_STUBS"
# stub claude: agents --json -> [], --bg -> backgrounded line, version
mkdir -p $HOME/stub && cat > $HOME/stub/claude <<'S'
#!/usr/bin/env bash
case "$*" in
  *"agents --json --all"*) cat "$HOME/stub/agents-all.json" 2>/dev/null || cat "$HOME/stub/agents.json" 2>/dev/null || echo '[]' ;;
  *"agents --json"*) cat "$HOME/stub/agents.json" 2>/dev/null || echo '[]' ;;
  *--version*) echo "2.1.346 (Claude Code)" ;;
  *--bg*) printf '%s\n' "$@" > "$HOME/stub/bg-args"; echo "backgrounded · $(cat "$HOME/stub/next-id" 2>/dev/null || echo deadbeef) · stub"; ;;
  "stop "*) if [ -f "$HOME/stub/stop.fail" ]; then echo "couldn't confirm $2 was stopped — the background service may be restarting" >&2; exit 1; fi
     echo "$2" >> "$HOME/stub/stop.log"; echo "stopped $2" ;;
  "rm "*) echo "$2" >> "$HOME/stub/rm.log"; echo "removed $2" ;;
  *) echo "stub: $*" ;;
esac
S
# desktop notifiers record their calls: the suite must make none (checked at the end)
for n in osascript notify-send powershell.exe pwsh.exe powershell; do printf '#!/usr/bin/env bash\necho "$0 $*" >> "$HOME/stub/notify.log"\n' > $HOME/stub/$n; chmod +x $HOME/stub/$n; done
chmod +x $HOME/stub/claude; export PATH=$HOME/stub:$PATH
git config --global user.email t@example.com; git config --global user.name t; git config --global init.defaultBranch main

# projects: a repo with rules, a repo without, a workspace with two repos
mkdir -p ~/dev && cd ~/dev
mkdir app && (cd app && git init -q && echo "# app" > CLAUDE.md && git add -A && git commit -qm init)
mkdir bare && (cd bare && git init -q && echo x > f && git add -A && git commit -qm init)
mkdir -p ws/backend ws/frontend && echo "# ws" > ws/CLAUDE.md
for r in backend frontend; do (cd ws/$r && git init -q && echo y > f && git add -A && git commit -qm init); done
python3 - <<'PY'
import json,os
h=os.path.expanduser("~")
json.dump({"projects":{f"{h}/dev/app":{"hasTrustDialogAccepted":True},f"{h}/dev/ws/backend":{"hasTrustDialogAccepted":True}}},open(f"{h}/.claude.json","w"))
PY

# done() is every part's last line: the counts the runner adds up.
done_part() { unset GIT_SSH_COMMAND GIT_TERMINAL_PROMPT; echo "$pass $fail" > "$E2T/counts"; }

# helpers more than one part uses
APP=$HOME/dev/app; TID=20261214-0000-demo; CD=$(cd $APP && cd "$(git rev-parse --git-common-dir)" && pwd -P)
sess() { # sess <id> <state> <status> <name> <cwd> [pid]: one `claude agents --json` entry
  printf '{"kind":"background","id":"%s","sessionId":"%s-0000","state":"%s","status":"%s","name":"%s","cwd":"%s"%s}' "$1" "$1" "$2" "$3" "$4" "$5" "${6:+,\"pid\":$6}"
}
agents() { local IFS=,; printf '[%s]\n' "$*" > ~/stub/agents.json; }
norm() { rm -f ~/stub/rm.log; }; nolog() { test ! -f ~/stub/rm.log; }
hook() { # hook <wrapper> <event> <message> [extra JSON]: one hook call from app's session
  printf '{"cwd":"%s","session_id":"dddd0001-0000","hook_event_name":"%s","last_assistant_message":"%s"%s}' "$APP" "$2" "$3" "${4:+,$4}" | bash "$P/scripts/hooks/$1.sh"
}
state() { $U reg get app Status; }
fresh() { $U reg set app Status=working Session=dddd0001 "Task ID=20260103-0000-truth" Level=L2 >/dev/null; }
ORCH=$(sess 0c0c0c0c working busy unigent $HOME/uhome 11); WORK1=$(sess aaaa0001 working busy other-20260101-0000-a-L1 /x/a 12)
WORK2=$(sess aaaa0002 working busy more-20260101-0000-b-L1 /x/b 13); WAIT1=$(sess aaaa0003 blocked idle third-20260101-0000-c-L1 /x/c 14)
WAIT2=$(sess aaaa0004 working waiting fourth-20260101-0000-d-L1 /x/d 15); BIG=$(sess aaaa0005 working busy other-20260101-0000-e-L3 /x/e 16)
brief() { printf 'Goal: %s\nDone when: x\n%s\n' "$1" "$2" > ~/uhome/briefs/h.md; }   # brief <goal> <extra line>
sent() { cat ~/stub/bg-args; }   # what the session was started with
go() { $U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app "$1" ~/uhome/briefs/h.md --slug "$2"; }
trust() { python3 -c 'import json,os,sys; p=os.path.expanduser("~/.claude.json"); d=json.load(open(p)); d["projects"][os.path.realpath(sys.argv[1])]={"hasTrustDialogAccepted":True}; json.dump(d,open(p,"w"))' "$1"; }
