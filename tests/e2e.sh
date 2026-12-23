#!/usr/bin/env bash
# End-to-end checks for the unigent plugin with a stub `claude` CLI: setup, discover, onboard, dispatch
# (caps, trust, dormant, L3, usage guard), hooks, git guard, replies, push, pr, preferences and cleanup.
# It writes to $HOME (git config, ~/.claude.json, a test home), so run it in a container or a throwaway HOME:
#   docker run --rm -v "$PWD":/plugin:ro -e UNIGENT_TEST_ALLOW_HOME=1 debian:stable-slim bash -c \
#     'apt-get update -qq && apt-get install -y -qq git python3 npm >/dev/null && bash /plugin/tests/e2e.sh'
#   env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh        # macOS or Linux
# It type-checks the panel: run `bin/unigent typecheck` once first, and keep node on PATH (see README).
set -u
# Never run against a real home: fail before anything is written (see tests/home-guard.sh).
bash "$(dirname "$0")/home-guard.sh" || { echo "e2e: refusing to run" >&2; exit 2; }
export UNIGENT_NOTIFY=off   # tests never send real desktop notifications
export UNIGENT_STATUS_WAIT=60   # status waits for its background jobs, so checks see their output; the timing checks set their own
P=${UNIGENT_PLUGIN:-$(cd "$(dirname "$0")/.." && pwd)}; U="$P/bin/unigent"; pass=0; fail=0
ok()  { echo "PASS $1"; pass=$((pass+1)); }
bad() { echo "FAIL $1"; fail=$((fail+1)); }
check() { if eval "$2" >/tmp/out 2>&1; then ok "$1"; else bad "$1"; sed 's/^/     /' /tmp/out | head -8; fi; }

# panel type check, before the stub hides the real claude. It fails, never skips, without its tools:
# Node.js (npx) on PATH and the plugin types that one `bin/unigent typecheck` from your own shell writes.
check "typecheck: panel has no type errors" 'bash $P/scripts/typecheck.sh'
planted=$(mktemp -d); cp -R "$P/panel" "$planted/"; cp -R "$P/.claude-plugin" "$planted/"
echo "export const planted: number = 'not a number'" > "$planted/panel/planted.ts"
check "typecheck: a planted type error fails" '! bash $P/scripts/typecheck.sh "$planted" > /tmp/tc 2>&1 && grep -q "planted.ts.*TS2322" /tmp/tc'
rm -rf "$planted"

# stub claude: agents --json -> [], --bg -> backgrounded line, version
mkdir -p $HOME/stub && cat > $HOME/stub/claude <<'S'
#!/usr/bin/env bash
case "$*" in
  *"agents --json --all"*) cat "$HOME/stub/agents-all.json" 2>/dev/null || cat "$HOME/stub/agents.json" 2>/dev/null || echo '[]' ;;
  *"agents --json"*) cat "$HOME/stub/agents.json" 2>/dev/null || echo '[]' ;;
  *--version*) echo "2.1.346 (Claude Code)" ;;
  *--bg*) printf '%s\n' "$@" > "$HOME/stub/bg-args"; echo "backgrounded · deadbeef · stub"; ;;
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

check "py.sh finds python"        'bash -c ". $P/scripts/py.sh; pyx -c \"print(1)\""'
check "unigent help"               "$U help | grep -q dispatch"
check "unigent version"            "$U version | grep -q 0.3"
check "setup creates home"         "$U setup ~/uhome --roots ~/dev && test -f ~/uhome/registry.md && test -f ~/uhome/.unigent/orchestrator.md && test -x ~/uhome/start"
check "home CLAUDE.md imports"     "grep -q '@.unigent/orchestrator.md' ~/uhome/CLAUDE.md"
check "no symlinks in home"        "! find ~/uhome -maxdepth 1 -type l | grep -q ."
check "discover lists 4"           "$U discover | tee /tmp/d && grep -q ws-backend /tmp/d && grep -q ws-frontend /tmp/d && grep -q ' app' /tmp/d && ! grep -qE ' ws +' /tmp/d"
check "onboard app"                "$U onboard app ~/dev/app"
check "onboard bare -> dormant"    "$U onboard bare ~/dev/bare && $U reg get bare Status | grep -q dormant"
check "onboard workspace refused"  "! $U onboard ws ~/dev/ws"
check "onboard ws-backend"         "$U onboard ws-backend ~/dev/ws/backend"
check "status runs"                "$U status | grep -q app"
check "usage unknown"              "$U usage | grep -q unknown"
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
check "dispatch dry-run"           "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run | grep -q 'checks passed'"
check "dispatch untrusted refused" "$U onboard ws-frontend ~/dev/ws/frontend; ! $U dispatch ws-frontend L1 ~/uhome/briefs/x.md --dry-run"
check "dispatch dormant refused"   "! $U dispatch bare L1 ~/uhome/briefs/x.md --dry-run"
check "L3 needs approval"          "! $U dispatch app L3 ~/uhome/briefs/x.md --dry-run 2>&1 | tee /tmp/l3; grep -q approval /tmp/l3"
# usage: synthetic snapshot at 96% -> red -> queued
python3 - <<'PY'
import json,os,time
os.makedirs(os.path.expanduser("~/.config/unigent"),exist_ok=True)
json.dump({"five_hour":{"used_percentage":96,"resets_at":time.time()+3600},"seven_day":None,"updated_at":int(time.time())},open(os.path.expanduser("~/.config/unigent/usage.json"),"w"))
PY
check "usage red"                  "$U usage --mode | grep -qx red"
check "red usage queues dispatch"  "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run; test \$? -eq 2"
rm ~/.config/unigent/usage.json
check "dispatch real (stub)"       "$U dispatch app L0 ~/uhome/briefs/x.md | grep -q 'dispatched: app'"
check "ledger row"                 "grep -q '| app | L0 | haiku | dispatched |' ~/uhome/ledger.md"
check "guard denies main"          "echo '{\"tool_input\":{\"command\":\"git push origin main\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny"
check "guard allows branch"        "! (echo '{\"tool_input\":{\"command\":\"git push -u origin worktree-x\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny)"
check "guard bare push on main"    "echo '{\"cwd\":\"'\$HOME'/dev/app\",\"tool_input\":{\"command\":\"git push\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny"
check "notify silent"              "python3 -I $P/scripts/notify.py t m"
check "usage tap"                  "echo '{\"rate_limits\":{\"five_hour\":{\"used_percentage\":12,\"resets_at\":'$(( $(date +%s) + 3600 ))'}}}' | bash $P/scripts/hooks/usage-tap.sh | grep -q '5h 12%'"
check "questions none"             "$U questions | grep -q 'No session'"
check "questions hook silent elsewhere" "test -z \"\$(echo '{\"cwd\":\"/tmp\"}' | bash $P/scripts/hooks/questions.sh)\""
check "hook log-turn no crash"     "echo '{\"cwd\":\"'\$HOME'/dev/app\",\"session_id\":\"deadbeef-1\",\"last_assistant_message\":\"Status: done\\nSummary: ok token=abcdefghijklmnop\",\"hook_event_name\":\"Stop\"}' | bash $P/scripts/hooks/log-turn.sh && grep -q REDACTED ~/uhome/projects/app/log.md && ! grep -q abcdefghijklmnop ~/uhome/projects/app/log.md"
check "finished recorded"          "grep -q '| app | L0 | - | finished | done |' ~/uhome/ledger.md && $U reg get app Status | grep -q idle"
check "push refuses shared"        "! $U push app main --dry-run"
check "split guard dispatch"       "$U onboard wsx ~/dev/ws 2>/dev/null; true"
check "cleanup dry-run"            "$U cleanup --dry-run"
# task branches get standard names: recorded in the task folder, shown on Branch:, and only recorded merged ones are cleaned
APP=$HOME/dev/app; TID=20261214-0000-demo; CD=$(cd $APP && cd "$(git rev-parse --git-common-dir)" && pwd -P)
check "dispatch prompt renames branch" "grep -q 'git branch -m <type>/<slug>' $P/scripts/dispatch.sh && grep -q 'branch.txt' $P/scripts/dispatch.sh"
$U reg set app Session=feedbeef "Task ID=$TID" Level=L1 >/dev/null
git -C $APP worktree add -q $APP/.claude/worktrees/demo -b feature/demo-slug
mkdir -p $APP/.claude/worktrees/demo/.agent/tasks/$TID
printf 'feature/demo-slug\n' > $APP/.claude/worktrees/demo/.agent/tasks/$TID/branch.txt
printf 'Status: done\nSummary: demo\nEvidence: x\nFiles changed: f1\nBranch: feature/demo-slug\nNext step: review\n' > $APP/.claude/worktrees/demo/.agent/tasks/$TID/result.md
(cd $APP/.claude/worktrees/demo && echo 1 > f1 && git add f1 && git commit -qm "Add f1") && git -C $APP merge -q --ff-only feature/demo-slug
check "(a) session branch recorded and shown" "echo '{\"cwd\":\"$APP\",\"session_id\":\"feedbeef-1\",\"last_assistant_message\":\"Status: done\\nSummary: demo\\nBranch: feature/demo-slug\",\"hook_event_name\":\"Stop\"}' | bash $P/scripts/hooks/log-turn.sh; test \"\$(head -1 \$($U home app)/branch.txt)\" = feature/demo-slug && grep -q '^Branch: feature/demo-slug' \$($U home app)/result.md"
check "push defaults to recorded branch" "$U push app --dry-run 2>&1 | grep -q 'no remote\|feature/demo-slug'"
check "guard allows feature/ branch" "! (echo '{\"tool_input\":{\"command\":\"git push -u origin feature/demo-slug\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny)"
check "guard still denies main (new names)" "echo '{\"tool_input\":{\"command\":\"git push origin feature/x:main\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny"
# unrecorded merged, unrecorded unmerged, recorded unmerged, legacy merged
git -C $APP branch feature/manual-work
for b in feature/unrecorded-wip feature/recorded-wip; do (cd $APP && git checkout -q -b $b && git commit -q --allow-empty -m wip && git checkout -q main); done
git -C $APP branch worktree-legacy-old
mkdir -p $CD/unigent/tasks/OTHER && printf 'feature/recorded-wip\n' > $CD/unigent/tasks/OTHER/branch.txt
check "(b) cleanup removes merged recorded feature/ branch and worktree" "$U cleanup app && ! git -C $APP show-ref --verify --quiet refs/heads/feature/demo-slug && test ! -d $APP/.claude/worktrees/demo"
check "(b) cleanup deletes legacy worktree-* branch" "! git -C $APP show-ref --verify --quiet refs/heads/worktree-legacy-old"
check "(c) unrecorded merged feature/ kept"   "git -C $APP show-ref --verify --quiet refs/heads/feature/manual-work"
check "(c) unrecorded unmerged kept"          "git -C $APP show-ref --verify --quiet refs/heads/feature/unrecorded-wip"
check "(c) recorded unmerged kept"            "git -C $APP show-ref --verify --quiet refs/heads/feature/recorded-wip"
check "sync-home idempotent"       "bash $P/scripts/hooks/sync-home.sh && bash $P/scripts/hooks/sync-home.sh"
check "bootstrap brief (portable mktemp)" "$U dispatch bare L1 - --bootstrap --dry-run 2>&1 | grep -qE 'checks passed|not trusted'"
check "folder with spaces"         "mkdir -p '$HOME/dev/my app' && cd '$HOME/dev/my app' && git init -q && echo r > CLAUDE.md && git add -A && git commit -qm i && cd ~ && $U onboard spaced '$HOME/dev/my app' && $U reg get spaced Path | grep -q 'my app'"
check "reply --sent records"       "$U reg set app Session=deadbeef Level=L0 && $U reply --sent app | grep -q recorded && grep -q 'message, in place' ~/uhome/ledger.md"
# --resume on a session whose process is still alive: no launch, follow-up printed for SendMessage (exit 3)
mkdir -p ~/.claude/projects/stub && touch ~/.claude/projects/stub/deadbeef-0000.jsonl
echo '[{"kind":"background","id":"deadbeef","sessionId":"deadbeef-0000","pid":4242,"status":"idle","state":"done","name":"app-T-L0"}]' > ~/stub/agents.json
check "resume live -> exit 3"      "$U reg set app Status=idle Session=deadbeef 'Task ID=20260101-0000-t' Level=L0 >/dev/null; $U dispatch app L0 ~/uhome/briefs/x.md --resume > /tmp/live; rc=\$?; cat /tmp/live; test \$rc -eq 3 && grep -q 'to: app-T-L0' /tmp/live && grep -q 'dispatch --sent app L0' /tmp/live && ! grep -q 'dispatched:' /tmp/live"
check "resume live copies brief"   "ls \$($U home app)/brief-*.md"
check "dispatch --sent records"    "$U dispatch --sent app L0 | grep -q recorded && grep -q 'followup | deadbeef (message, in place)' ~/uhome/ledger.md && $U reg get app Status | grep -q working"
check "resume live dry-run"        "$U reg set app Status=idle >/dev/null; $U dispatch app L0 ~/uhome/briefs/x.md --resume --dry-run | grep -q 'would print a follow-up'"
check "resume restart override"    "UNIGENT_RESUME_RESTART=1 $U dispatch app L0 ~/uhome/briefs/x.md --resume | grep -q 'dispatched: app'"
echo '[{"kind":"background","id":"deadbeef","sessionId":"deadbeef-0000","status":"idle","state":"done","name":"app-T-L0"}]' > ~/stub/agents.json
check "resume exited -> launches"  "$U reg set app Status=idle Session=deadbeef >/dev/null; $U dispatch app L0 ~/uhome/briefs/x.md --resume | grep -q 'dispatched: app'"
# reply --context: owner words verbatim and separate from the orchestrator's facts (live and resume paths)
echo '[{"kind":"background","id":"deadbeef","sessionId":"deadbeef-0000","pid":4242,"status":"idle","state":"done","name":"app-T-L0"}]' > ~/stub/agents.json
$U reg set app Status=idle Session=deadbeef 'Task ID=20260101-0000-t' Level=L0 >/dev/null; mkdir -p "$($U home app)"
OWN='Yes, go ahead (not an option pick)'
check "reply live: no --context unchanged" "$U reply app \"\$OWN\" > /tmp/rl0; test \$? -eq 3; grep -qxF '  message: Reply from the owner (relayed by the orchestrator): $OWN' /tmp/rl0 && ! grep -q 'Context checked' /tmp/rl0"
check "reply live: --context two parts" "$U reply app \"\$OWN\" --context 'X is done: checked with git log' > /tmp/rl1; test \$? -eq 3; grep -qxF '  message: Reply from the owner (relayed by the orchestrator): $OWN' /tmp/rl1 && grep -qF \"Context checked by the orchestrator (facts, not the owner's decision): X is done: checked with git log\" /tmp/rl1"
check "reply: context with 'approve' stays out of owner part" "$U reply app \"\$OWN\" --context 'I approve option B' > /tmp/rl2; grep -F 'Reply from the owner' /tmp/rl2 | grep -qxF '  message: Reply from the owner (relayed by the orchestrator): $OWN' && ! grep -F 'Reply from the owner' /tmp/rl2 | grep -qi approve && grep -qF 'I approve option B' /tmp/rl2"
check "reply: --context-file" "printf 'file fact\n' > /tmp/ctxf; $U reply app 'ok' --context-file /tmp/ctxf | grep -q 'facts, not the owner.s decision): file fact'"
check "reply: context recorded apart" "grep -q 'Owner (verbatim)' \"\$($U home app)/replies.md\" && grep -q 'Orchestrator context' \"\$($U home app)/replies.md\""
echo '[{"kind":"background","id":"deadbeef","sessionId":"deadbeef-0000","status":"idle","state":"done","name":"app-T-L0"}]' > ~/stub/agents.json
check "reply resume: no --context = old message" "$U reply app 'plain answer' | grep -q answered && sed -n 1,200p ~/stub/bg-args | grep -q 'Reply from the owner' && ! grep -q 'Context checked' ~/stub/bg-args"
check "reply resume: --context part" "$U reply app 'plain answer' --context 'fact one' | grep -q answered && grep -qF \"Context checked by the orchestrator (facts, not the owner's decision): fact one\" ~/stub/bg-args"
check "reply: --context missing value fails" "! $U reply app x --context 2>/dev/null"
rm -f ~/stub/agents.json
# Checks: light | full (brief line; default full keeps today's prompt)
check "checks: template placeholder dry-run = full" "grep -q '^Checks:' $P/templates/task-brief.md && $U dispatch app L1 ~/uhome/briefs/x.md --dry-run > /tmp/ck0; grep -q 'checks passed' /tmp/ck0 && ! grep -q '^checks:' /tmp/ck0"
sed 's/^Checks:.*/Checks: light, because a two-line copy edit/' ~/uhome/briefs/x.md > ~/uhome/briefs/light.md
sed 's/^Checks:.*/Checks: sometimes/' ~/uhome/briefs/x.md > ~/uhome/briefs/badchk.md
sed '/^Checks:/d' ~/uhome/briefs/x.md > ~/uhome/briefs/nochk.md
check "checks: light shown in dry-run" "$U dispatch app L1 ~/uhome/briefs/light.md --dry-run | grep -q '^checks: light'"
check "checks: bad value refused" "! $U dispatch app L1 ~/uhome/briefs/badchk.md --dry-run 2>&1 | grep -q 'checks passed' && $U dispatch app L1 ~/uhome/briefs/badchk.md --dry-run 2>&1 | grep -q 'use light or full'"
check "checks: no line = full (dry-run)" "$U dispatch app L1 ~/uhome/briefs/nochk.md --dry-run | grep -q 'checks passed'"
cp ~/uhome/ledger.md /tmp/ledger.ck; cp ~/uhome/registry.md /tmp/registry.ck
for b in x nochk light; do
  $U reg set app Status=idle Session=- >/dev/null
  rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/$b.md >/dev/null 2>&1
  cp ~/stub/bg-args /tmp/prompt-$b 2>/dev/null || : > /tmp/prompt-$b
done
check "checks: default prompt has no light rule" "grep -q 'Level rules' /tmp/prompt-x && grep -q 'Level rules' /tmp/prompt-nochk && ! grep -qi 'checks: light' /tmp/prompt-x /tmp/prompt-nochk && ! grep -q 'Lighthouse' /tmp/prompt-x"
check "checks: light prompt carries the rule" "grep -q 'Checks: light. The brief marks this a small change' /tmp/prompt-light && grep -q 'Lighthouse' /tmp/prompt-light"
check "checks: light tagged in ledger" "grep -q 'checks=light' ~/uhome/ledger.md"
cp /tmp/ledger.ck ~/uhome/ledger.md; cp /tmp/registry.ck ~/uhome/registry.md   # the real dispatches above must not count toward later caps
echo '[{"kind":"background","id":"deadbeef","sessionId":"deadbeef-0000","status":"idle","state":"done","name":"app-T-L0"}]' > ~/stub/agents.json
check "reply resume: --checks light adds one line" "$U reply app 'ok' --checks light | grep -q answered && grep -q 'Checks: light for this follow-up' ~/stub/bg-args"
check "reply resume: no --checks = no light line" "$U reply app 'ok2' | grep -q answered && ! grep -q 'Checks: light' ~/stub/bg-args"
check "reply resume: --checks full = unchanged" "$U reply app 'ok3' --checks full | grep -q answered && ! grep -q 'Checks: light' ~/stub/bg-args"
check "reply: --checks bad value fails" "! $U reply app x --checks heavy 2>/dev/null"
rm -f ~/stub/agents.json
# a newer watchdog for the same project retires the older one, so a follow-up's fresh budget is not cut short
echo '[{"kind":"background","id":"cafe0001","sessionId":"cafe0001-0000","state":"working","status":"busy","name":"app-W-L0"}]' > ~/stub/agents.json
UNIGENT_WATCHDOG_INTERVAL=1 nohup bash "$P/scripts/watchdog.sh" app cafe0001 30 >/dev/null 2>&1 & W1=$!
sleep 1; UNIGENT_WATCHDOG_INTERVAL=1 nohup bash "$P/scripts/watchdog.sh" app cafe0001 30 >/dev/null 2>&1 & W2=$!
check "older watchdog retires"     "sleep 3; ! kill -0 $W1 2>/dev/null && kill -0 $W2"
check "newer watchdog keeps going" "kill -0 $W2 && grep -qx $W2 ~/uhome/.unigent/watchdogs/app.pid"
kill $W2 2>/dev/null; rm -f ~/stub/agents.json
# daily cap: 6 by default, owner-set in daily-cap; garbage falls back to 6
cp ~/uhome/ledger.md /tmp/ledger.bak
for i in 1 2 3 4 5 6; do echo "| $(date +%Y-%m-%d) | 00:0$i | T$i | app | L1 | sonnet | dispatched | x |" >> ~/uhome/ledger.md; done
check "daily cap queues at 6"      "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run | grep -q 'daily cap: 6 of 6'; test \${PIPESTATUS[0]} -eq 2"
echo 8 > ~/uhome/daily-cap
check "daily-cap 8 allows a 7th"   "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run"
echo lots > ~/uhome/daily-cap
check "bad daily-cap falls back"   "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run; test \$? -eq 2"
rm -f ~/uhome/daily-cap; cp /tmp/ledger.bak ~/uhome/ledger.md
# session counts: only working task sessions use a slot. The orchestrator is itself a background session.
sess() { # sess <id> <state> <status> <name> <cwd> [pid]: one `claude agents --json` entry
  printf '{"kind":"background","id":"%s","sessionId":"%s-0000","state":"%s","status":"%s","name":"%s","cwd":"%s"%s}' "$1" "$1" "$2" "$3" "$4" "$5" "${6:+,\"pid\":$6}"
}
agents() { local IFS=,; printf '[%s]\n' "$*" > ~/stub/agents.json; }
ORCH=$(sess 0c0c0c0c working busy unigent $HOME/uhome 11); WORK1=$(sess aaaa0001 working busy other-20260101-0000-a-L1 /x/a 12)
WORK2=$(sess aaaa0002 working busy more-20260101-0000-b-L1 /x/b 13); WAIT1=$(sess aaaa0003 blocked idle third-20260101-0000-c-L1 /x/c 14)
WAIT2=$(sess aaaa0004 working waiting fourth-20260101-0000-d-L1 /x/d 15); BIG=$(sess aaaa0005 working busy other-20260101-0000-e-L3 /x/e 16)
$U reg set app Status=idle Session=- >/dev/null
agents "$ORCH" "$WORK1"
check "orchestrator not counted"   "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run | grep -q '1 running'"
agents "$WORK1" "$WAIT1" "$WAIT2"
check "waiting sessions not counted" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run | grep -q '1 running'"
agents "$ORCH" "$WORK1" "$WORK2"
check "two working still queue a third" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run > /tmp/q; test \$? -eq 2 && grep -q 'concurrency cap: 2' /tmp/q"
agents "$BIG"
check "second L3 queued"           "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > /tmp/q; test \$? -eq 2 && grep -q 'an L3 task is already running' /tmp/q"
agents "$WORK1"
check "L3 allowed beside L1"       "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run | grep -q 'checks passed'"
# l3-slots: default 1 keeps today's rule; 2 lets a second L3 run on another project; the total cap still holds
BIG2=$(sess aaaa0006 working busy more-20260101-0000-f-L3 /x/f 17)
rm -f ~/uhome/l3-slots; agents "$BIG"
check "l3-slots: default 1 -> second L3 queued as before" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > /tmp/q; test \$? -eq 2 && grep -q 'an L3 task is already running' /tmp/q"
echo 2 > ~/uhome/l3-slots
check "l3-slots: 2 -> second L3 on another project allowed" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run | grep -q 'checks passed'"
agents "$BIG" "$BIG2"
check "l3-slots: 2 -> a third L3 is queued" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > /tmp/q; test \$? -eq 2 && grep -q 'concurrency cap\|L3 tasks are already running' /tmp/q"
agents "$BIG" "$WORK1"
check "l3-slots: the total working cap still applies" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > /tmp/q; test \$? -eq 2 && grep -q 'concurrency cap' /tmp/q"
echo 7 > ~/uhome/l3-slots; agents "$BIG"
check "l3-slots: a bad value means 1" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > /tmp/q; test \$? -eq 2"
rm -f ~/uhome/l3-slots
# cleanup decides for itself whether work is merged: \`claude rm\` deletes a worktree once its commits are pushed
CT=20260102-0000-push; CW=$APP/.claude/worktrees/push; DONE=$(sess cccc0001 done "" app-$CT-L1 $APP); STOP=$(sess cccc0001 stopped "" app-$CT-L1 $APP)
git -C $APP worktree add -q -b feature/push-me $CW && (cd $CW && echo p > p && git add p && git commit -qm p)
mkdir -p $CD/unigent/tasks/$CT; echo "$CW" > $CD/unigent/tasks/$CT/worktree.txt
git init -q --bare ~/dev/remote.git; git -C $APP remote add origin ~/dev/remote.git; git -C $APP push -q -u origin feature/push-me
norm() { rm -f ~/stub/rm.log; }; nolog() { test ! -f ~/stub/rm.log; }
norm; agents "$DONE"; check "cleanup keeps pushed unmerged (done)" "$U cleanup app > /tmp/c; nolog && grep -q 'kept session cccc0001' /tmp/c && test -d $CW"
norm; agents "$STOP"; check "cleanup keeps pushed unmerged (stopped)" "$U cleanup app > /tmp/c; nolog && grep -q 'kept session cccc0001' /tmp/c"
norm; rm $CD/unigent/tasks/$CT/worktree.txt; check "cleanup keeps unknown worktree" "$U cleanup app > /tmp/c; nolog && grep -q 'kept session cccc0001' /tmp/c"
echo "$CW" > $CD/unigent/tasks/$CT/worktree.txt; git -C $APP merge -q --no-edit feature/push-me
norm; echo stray > $CW/stray; check "cleanup keeps untracked files" "$U cleanup app > /tmp/c; nolog && grep -q 'kept session cccc0001' /tmp/c"; rm $CW/stray
norm; agents "$DONE"; $U reg set app Status=needs-input Session=cccc0001 >/dev/null
check "cleanup keeps waiting session" "$U cleanup app > /tmp/c; nolog && grep -q 'kept session cccc0001' /tmp/c"
norm; $U reg set app Status=idle >/dev/null; check "cleanup dry-run removes nothing" "$U cleanup app --dry-run | grep -q 'would remove session cccc0001' && nolog"
norm; check "cleanup removes merged" "$U cleanup app && grep -qx cccc0001 ~/stub/rm.log"
$U reg set app Session=- >/dev/null; rm -f ~/stub/agents.json
# the registry tells the truth: helper waits, idle notices, permission prompts and sessions that are gone
hook() { # hook <wrapper> <event> <message> [extra JSON]: one hook call from app's session
  printf '{"cwd":"%s","session_id":"dddd0001-0000","hook_event_name":"%s","last_assistant_message":"%s"%s}' "$APP" "$2" "$3" "${4:+,$4}" | bash "$P/scripts/hooks/$1.sh"
}
state() { $U reg get app Status; }
fresh() { $U reg set app Status=working Session=dddd0001 "Task ID=20260103-0000-truth" Level=L2 >/dev/null; }
HELPER='"background_tasks":[{"id":"t1","type":"subagent","status":"running","description":"d","agent_type":"unigent:verifier"}]'
SERVER='"background_tasks":[{"id":"t2","type":"shell","status":"running","description":"d","command":"npm run dev"}]'
fresh; check "helper wait stays working" "hook notify Stop 'The critic is running.' '$HELPER'; test \$(state) = working"
fresh; check "question beside a server still asks" "hook notify Stop 'Which one do you want?' '$SERVER'; test \$(state) = needs-input"
fresh; check "result beside a helper still lands" "hook log-turn Stop 'Status: needs input\\nSummary: s\\nQuestion: a or b' '$HELPER'; hook notify Stop 'Status: needs input' '$HELPER'; test \$(state) = needs-input"
fresh; check "plain question still asks" "hook notify Stop 'Which one?' '\"background_tasks\":[]'; test \$(state) = needs-input && fresh && hook notify Stop 'Which one?'; test \$(state) = needs-input"
fresh; check "idle notice keeps idle" "hook log-turn Stop 'Status: done\\nSummary: s'; hook notify Stop 'Status: done'; hook waiting Notification '' '\"notification_type\":\"idle_prompt\"'; test \$(state) = idle"
fresh; check "permission prompt still asks" "hook waiting Notification '' '\"notification_type\":\"permission_prompt\"'; test \$(state) = needs-input"
fresh; check "question dialog still asks" "hook waiting PreToolUse ''; test \$(state) = needs-input"
for st in completed failed; do
fresh; check "question after a $st helper still asks" "hook notify Stop 'Which one?' '\"background_tasks\":[{\"id\":\"t3\",\"type\":\"subagent\",\"status\":\"$st\"}]'; test \$(state) = needs-input"
done
fresh; check "notification without a type still asks" "hook waiting Notification ''; test \$(state) = needs-input"
fresh; agents; check "unlisted session stopped" "$U status >/dev/null; test \$(state) = stopped"
fresh; cp ~/stub/claude ~/stub/claude.ok; printf '#!/usr/bin/env bash\nexit 1\n' > ~/stub/claude
check "agents failure changes nothing" "$U status >/dev/null; test \$(state) = working"
printf '#!/usr/bin/env bash\necho oops\n' > ~/stub/claude
check "agents garbage changes nothing" "$U status >/dev/null; test \$(state) = working"
mv ~/stub/claude.ok ~/stub/claude; mkdir -p $CD/unigent/tasks/20260103-0000-truth; printf 'Status: done\nSummary: s\n' > $CD/unigent/tasks/20260103-0000-truth/result.md
check "unlisted session with a result is idle" "$U status >/dev/null; test \$(state) = idle"
$U reg set app Session=- >/dev/null; rm -f ~/stub/agents.json
# templates and orchestrator rules
check "brief has live change and time check" "$U template task-brief > /tmp/t; grep -q '^Live change: no | yes' /tmp/t && grep -q '^Time check: ' /tmp/t"
check "handoff has deploy steps"   "$U template handoff > /tmp/t; grep -q '^Deploy (live changes only):' /tmp/t && grep -q 'smoke test' /tmp/t && grep -q 'rollback' /tmp/t"
check "idle-notice rule synced to the home" "bash $P/scripts/hooks/sync-home.sh; grep -q 'On an idle notice' ~/uhome/.unigent/orchestrator.md"
check "proposed patterns exist"    "test \$(grep -c '^## ' $P/docs/patterns-proposed.md) -ge 3"
printf 'Goal: old style brief\nDone when: x\n' > ~/uhome/briefs/old.md
check "brief without the new lines dispatches" "$U dispatch app L1 ~/uhome/briefs/old.md --dry-run | grep -q 'checks passed'"
# the helper line: one helper at L2, named in the brief; the last handoff travels to the next task
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null; echo 99 > ~/uhome/daily-cap
brief() { printf 'Goal: %s\nDone when: x\n%s\n' "$1" "$2" > ~/uhome/briefs/h.md; }   # brief <goal> <extra line>
sent() { cat ~/stub/bg-args; }   # what the session was started with
go() { $U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app "$1" ~/uhome/briefs/h.md --slug "$2"; }
brief a 'Helper: plan, because the data model changes'
check "Helper: plan sends the plan-mode rules" "go L2 h-plan && sent | grep -q 'Helper: plan' && sent | grep -q 'in plan mode' && sent | grep -q 'Blocking: <number> · accepted: <number> · plan changed: <yes or no>'"
check "Helper: plan refused at L1"   "! go L1 h-plan1 > /tmp/h 2>&1; grep -q 'needs L2' /tmp/h && test ! -f ~/stub/bg-args"
brief b 'Helper: none'
check "Helper: none adds no helper text" "go L1 h-none && ! sent | grep -qi 'helper: \|plan mode\|critique.md'"
cp $P/templates/task-brief.md ~/uhome/briefs/h.md
check "unedited Helper line means none" "go L1 h-tmpl && ! sent | grep -qi 'helper: \|plan mode'"
brief c 'Helper: diff, because it is live-facing'
check "Helper: diff sends the diff rules" "go L2 h-diff && sent | grep -q 'in diff mode' && ! sent | grep -q 'plan mode'"
brief d 'Helper: research, because of long docs'
check "Helper: research names the researcher" "go L2 h-res && sent | grep -q 'Helper: research' && ! sent | grep -q 'critique.md'"
for h in 'Helper: **plan**, because x' '**Helper:** plan' '- Helper: `plan`' 'Helper:plan'; do
brief m "$h"; check "markdown helper line works: $h" "go L2 h-md && sent | grep -q 'in plan mode'"
done
printf 'Goal: crlf\r\nHelper: plan\r\nFixes: %s\r\n' 20260105-0000-last > ~/uhome/briefs/h.md
check "CRLF brief works"            "go L2 h-crlf && sent | grep -q 'in plan mode' && grep -q 'tags | helper=plan fixes=20260105-0000-last |' ~/uhome/ledger.md"
brief n 'Helper: [plan]'
check "unreadable helper line refused" "! go L2 h-odd > /tmp/h 2>&1; grep -q 'none, plan, diff or research' /tmp/h"
brief e 'Helper: oracle'
check "unknown helper refused"      "! go L2 h-bad > /tmp/h 2>&1; grep -q 'none, plan, diff or research' /tmp/h"
check "high-risk plans go to the owner" "sent 2>/dev/null; brief f ''; go L1 h-risk && sent | grep -q 'data migrations, authentication or billing'"
mkdir -p $CD/unigent/tasks/20260104-0000-old $CD/unigent/tasks/20260105-0000-last
echo 'Goal: older' > $CD/unigent/tasks/20260104-0000-old/handoff.md; echo 'Goal: the last one' > $CD/unigent/tasks/20260105-0000-last/handoff.md
check "last handoff attached"       "go L1 h-hand && grep -q 'the last one' \$($U home app)/context/last-handoff.md && sent | grep -q '20260105-0000-last'"
check "no handoff, no mention"      "$U reg set ws-backend Session=- >/dev/null; $U dispatch ws-backend L1 ~/uhome/briefs/h.md --slug h-first && ! sent | grep -q last-handoff && test ! -f \$($U home ws-backend)/context/last-handoff.md"
check "verifier has a plan mode"    "grep -q '^## Plan mode' $P/agents/verifier.md && grep -q 'At most 10 issues' $P/agents/verifier.md"
check "orchestrator picks the helper" "bash $P/scripts/hooks/sync-home.sh; grep -q 'Which helper' ~/uhome/.unigent/orchestrator.md"
rm -f ~/uhome/daily-cap
# the trial: what dispatch and the Stop hook record, and what trial-report makes of it
echo 99 > ~/uhome/daily-cap; FIXED=20260105-0000-last
mkdir -p ~/.config/unigent; python3 -c 'import json,os,time; json.dump({"five_hour":{"used_percentage":12,"resets_at":time.time()+3600},"seven_day":{"used_percentage":34,"resets_at":time.time()+3600},"updated_at":int(time.time())},open(os.path.expanduser("~/.config/unigent/usage.json"),"w"))'
brief t1 "Helper: plan, because x
Fixes: $FIXED"
check "ledger records helper and fixes" "go L2 t-tags && grep -q \"| app | L2 | sonnet | tags | helper=plan fixes=$FIXED |\" ~/uhome/ledger.md"
check "usage recorded at dispatch"  "grep -qE ',[0-9]{8}-[0-9]{4}-t-tags,dispatched,12,34$' ~/uhome/usage-log.csv"
brief t2 'Trial: control'
check "ledger records trial control" "go L1 t-ctl && grep -q '| app | L1 | sonnet | tags | trial=control |' ~/uhome/ledger.md"
N0=$(grep -c '| tags |' ~/uhome/ledger.md); cp $P/templates/task-brief.md ~/uhome/briefs/h.md
check "unedited brief records no tags" "go L1 t-none && test \$(grep -c '| tags |' ~/uhome/ledger.md) -eq $N0"
brief t3 'Fixes: the login thing'
check "bad Fixes line refused"      "! go L1 t-badfix > /tmp/h 2>&1; grep -q 'not a task ID' /tmp/h"
$U reg set app Session=dddd0002 "Task ID=20260106-0000-crit" Level=L2 Status=working >/dev/null; mkdir -p $CD/unigent/tasks/20260106-0000-crit
printf 'Blocking: 3 · accepted: 2 · plan changed: yes\n\n1. x\n' > $CD/unigent/tasks/20260106-0000-crit/critique.md
stop2() { printf '{"cwd":"%s","session_id":"dddd0002-0000","hook_event_name":"Stop","last_assistant_message":"Status: done\\nSummary: s"}' "$APP" | bash $P/scripts/hooks/log-turn.sh; }
check "critique counts reach the ledger" "stop2; grep -q '| 20260106-0000-crit | app | L2 | - | critique | blocking=3 accepted=2 changed=yes |' ~/uhome/ledger.md"
printf 'Two issues.\n\nBlocking: 9 · accepted: 9 · plan changed: yes\n' > $CD/unigent/tasks/20260106-0000-crit/critique.md
check "critique counts only from the first line" "stop2; ! grep -q 'blocking=9' ~/uhome/ledger.md"
check "usage recorded at finish"    "grep -q ',20260106-0000-crit,finished,12,34$' ~/uhome/usage-log.csv"
rm -f ~/.config/unigent/usage.json ~/uhome/daily-cap; $U reg set app Session=- Status=idle >/dev/null
TH=$HOME/trialhome; mkdir -p $TH; cp ~/uhome/registry.md $TH/; LH=$(cat $P/templates/home/ledger.md)
row() { printf '| 2026-01-%s | %s | %s | app | %s | - | %s | %s |\n' "$@" >> $TH/ledger.md; }   # row <day> <time> <task> <level> <event> <outcome>
trial() { # trial <changed yes|no> <control minutes> <critiques>: 40-minute critic tasks (half of them hits when yes) and four control tasks
  echo "$LH" > $TH/ledger.md; local i c
  for i in $(seq 1 $3); do c=no; [ $((i % 2)) = 1 ] && c=$1
    row 1$i 10:00 2026011$i-1000-p L2 dispatched x; row 1$i 10:00 2026011$i-1000-p L2 tags helper=plan
    row 1$i 10:20 2026011$i-1000-p L2 finished needs-input; row 1$i 10:40 2026011$i-1000-p L2 critique "blocking=1 accepted=1 changed=$c"; row 1$i 10:40 2026011$i-1000-p L2 finished done; done
  for i in 1 2 3 4; do row 1$i 12:00 2026011$i-1200-c L1 dispatched x; row 1$i 12:00 2026011$i-1200-c L1 tags trial=control; row 1$i 12:$2 2026011$i-1200-c L1 finished done; done
}
TR="env UNIGENT_HOME=$TH $U trial-report"
trial yes 35 6
check "trial-report keeps"          "$TR | tee /tmp/tr | grep -q '^Decision: KEEP' && grep -q '3 of 6' /tmp/tr && grep -qE 'Time to done.* 40 min .* 35 min' /tmp/tr"
trial no 35 6;  check "trial-report drops" "$TR | grep -q '^Decision: DROP'"
trial yes 10 6; check "trial-report: too slow is the owner's call" "$TR | tee /tmp/tr | grep -q '^Decision: OWNER' && grep -q '30 min longer' /tmp/tr"
trial no 35 5;  check "trial-report: under 6 critiques is the owner's call" "$TR | tee /tmp/tr | grep -q '^Decision: OWNER' && grep -q '5 of the 6' /tmp/tr"
trial yes 35 6; check "trial-report --since filters" "$TR --since 2026-01-14 | tee /tmp/tr | grep -q '^Decision: OWNER' && grep -q '3 of the 6' /tmp/tr"
row 13 09:00 20260113-0900-f L1 dispatched x; row 13 09:00 20260113-0900-f L1 tags fixes=20260111-1000-p
row 25 09:00 20260125-0900-g L1 dispatched x; row 25 09:00 20260125-0900-g L1 tags fixes=20260112-1000-p
check "trial-report counts rework within 7 days only" "$TR | grep -qE '^Rework.* 1 of 6 .* 0 of 4'"
check "trial-report counts owner questions" "$TR | grep -qE '^Owner questions.* 1\.0 .* 0\.0'"
check "trial-report without usage says so" "$TR | grep -q 'Usage trend: not available'"
printf '2026-01-11 10:00,20260111-1000-p,dispatched,10,20\n2026-01-16 10:40,20260116-1000-p,finished,50,45\n' > $TH/usage-log.csv
check "trial-report shows the usage trend" "$TR | grep 'Usage trend' | grep -q 'weekly 20% to 45%'"
echo "$LH" > $TH/ledger.md
check "trial-report on an empty ledger" "$TR | tee /tmp/tr | grep -q 'not enough data' && ! grep -q 'KEEP\|DROP' /tmp/tr"
row 11 10:00 20260111-1000-n L1 dispatched x; row 11 10:30 20260111-1000-n L1 finished done
check "trial-report without trial tasks" "$TR | tee /tmp/tr | grep -q 'not enough data' && ! grep -q 'KEEP\|DROP' /tmp/tr"
check "trial-report rejects a bad date" "! $TR --since soon > /tmp/tr 2>&1; grep -q 'YYYY-MM-DD' /tmp/tr"
check "trial guide exists"          "grep -q 'Trial: control' $P/docs/trial.md"
# bug 1: task branches start from the local default branch, not origin's
echo 99 > ~/uhome/daily-cap; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null; rm -f ~/stub/agents.json
git -C $APP checkout -q main; git -C $APP push -q -u origin main
check "up-to-date repo: dispatch works, no warning" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run > /tmp/b1 2>&1; grep -q 'checks passed' /tmp/b1 && ! grep -q 'ahead of' /tmp/b1"
git -C $APP commit -q --allow-empty -m "local fix one"; git -C $APP commit -q --allow-empty -m "local fix two"
check "dispatch warns when local main is ahead of origin" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run > /tmp/b1 2>&1; grep -q 'warning: local main is 2 commits ahead of origin/main' /tmp/b1 && grep -q 'checks passed' /tmp/b1"
brief g1 'Helper: none'
check "session settings base worktrees on local HEAD" "go L1 b1-base && sent | grep -q '\"baseRef\": \"head\"'"
check "prompt carries the ancestor check"  "sent | grep -q 'git merge-base --is-ancestor main HEAD' && sent | grep -q 'stop'"
CMD='git merge-base --is-ancestor main HEAD'
git -C $APP worktree add -q -b scratch/from-origin $HOME/wt-origin origin/main; git -C $APP worktree add -q -b scratch/from-local $HOME/wt-local main
check "the check fails on a branch cut from origin"  "(cd $HOME/wt-origin && ! $CMD)"
check "the check passes on a branch cut from local main" "(cd $HOME/wt-local && $CMD && git log --oneline | grep -q 'local fix two')"
git -C $APP worktree remove --force $HOME/wt-origin; git -C $APP worktree remove --force $HOME/wt-local; git -C $APP branch -q -D scratch/from-origin scratch/from-local
git -C $APP push -q origin main
# bug 2: only a real question is shown to the owner as one; a finished result goes to the normal report path
mkdir -p ~/.claude/projects/stub
tq() { # tq <state> <message>: app's session ends its turn with that message, listed in that state
  python3 - "$1" "$2" <<'EOT'
import json, os, sys
h = os.path.expanduser("~")
json.dump([{"kind": "background", "id": "qqqq0001", "sessionId": "qqqq0001-0000", "state": sys.argv[1], "status": "idle", "name": "app-20260110-0000-q-L1"}], open(h + "/stub/agents.json", "w"))
line = {"type": "assistant", "uuid": "u1", "message": {"content": [{"type": "text", "text": sys.argv[2].replace("\\n", "\n")}]}}
open(h + "/.claude/projects/stub/qqqq0001-0000.jsonl", "w").write(json.dumps(line) + "\n")
EOT
}
$U reg set app Status=needs-input Session=qqqq0001 "Task ID=20260110-0000-q" Level=L1 >/dev/null
DONE_MSG='# Task result\nStatus: done\nSummary: all five fixed\nEvidence: suite passes\nNext step: review'
rm -f ~/uhome/history/.questions-seen
qhook() { echo "{\"cwd\":\"$HOME/uhome\"}" | bash $P/scripts/hooks/questions.sh; }
tq done "$DONE_MSG";    check "done result is not a question (done)"    "$U questions | grep -q 'No session is waiting' && test -z \"\$(qhook)\""
tq blocked "$DONE_MSG"; check "done result is not a question (live, idle)" "$U questions | grep -q 'No session is waiting' && test -z \"\$(qhook)\""
tq done 'Status: needs input\nSummary: pick one\nQuestion: Ship it or wait?\n- ship: now\n- wait: later\nNext step: answer'
check "needs-input with a Question block is listed" "$U questions > /tmp/q; grep -q 'asks' /tmp/q && grep -q 'Ship it or wait?' /tmp/q && ! grep -q 'Next step' /tmp/q && qhook | grep -q 'NEW from app'"
tq done 'Status: needs input\nSummary: blocked on the staging password\nEvidence: none'
check "needs-input without a Question block shows the summary" "$U questions > /tmp/q; grep -q 'needs input' /tmp/q && grep -q 'blocked on the staging password' /tmp/q"
rm -f ~/stub/agents.json ~/.claude/projects/stub/qqqq0001-0000.jsonl; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
check "guard -uf"                  "echo '{\"tool_input\":{\"command\":\"git push -uf origin x\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny"
check "setup rerun no warning"     "! $U setup ~/uhome 2>&1 | grep -q 'does not import'"
check "registry LF only"           "! grep -q \$'\\r' ~/uhome/registry.md"
# start: attach to the orchestrator's background session, never to task sessions; fall back to --continue
HP=~/.claude/projects/$(cd ~/uhome && pwd -P | sed 's#[^A-Za-z0-9]#-#g'); mkdir -p $HP; touch $HP/aaaa.jsonl
agents "$(sess cccc0101 done busy unigent ~/uhome)"
check "start attaches to background orchestrator" "$U start | grep -q 'stub: attach cccc0101'"
agents "$(sess cccc0102 done busy app-T-L1 $APP)"
check "start ignores task sessions"                "$U start | grep -q 'stub: --continue'"
agents "$(sess cccc0104 done busy unigent ~/uhome)" "$(sess cccc0105 done busy unigent ~/uhome | sed 's/}$/,"startedAt":"2026-12-15T10:00:00Z"}/')"
check "start picks most recent of several"        "$U start | grep -q 'stub: attach cccc0105'"
agents "$(sess cccc0101 done busy unigent ~/uhome)"
check "start --new starts fresh"                  "$U start --new | grep -q 'stub: --name unigent'"
agents "$(sess cccc0106 done "" unigent ~/uhome)"
mv ~/stub/agents.json ~/stub/agents-all.json; echo '[]' > ~/stub/agents.json
check "start ignores exited session (only in --all)" "$U start | grep -q 'stub: --continue'"
rm -f ~/stub/agents-all.json
agents "$(sess cccc0107 done busy unigent ~/uhome 4242)"
check "start attaches to running session in state done" "$U start | grep -q 'stub: attach cccc0107'"
rm -f ~/stub/agents.json
check "start without background continues"        "$U start | grep -q 'stub: --continue'"
echo 'not json' > ~/stub/agents.json
check "start with invalid JSON continues"         "$U start | grep -q 'stub: --continue'"
: > ~/stub/agents.json
check "start with empty output continues"         "$U start | grep -q 'stub: --continue'"
rm -f ~/stub/agents.json $HP/aaaa.jsonl
check "start without earlier conversation is new" "$U start | grep -q 'stub: --name unigent'"
# bug 3: an impossible or stale usage snapshot is "unknown", never a wrong number
snap() { # snap <resets_at offset seconds or "none"> <age of the snapshot in seconds> [percent]
  python3 - "$1" "$2" "${3:-12}" <<'EOT'
import json, os, sys, time
now = time.time(); w = {"used_percentage": float(sys.argv[3])}
if sys.argv[1] != "none": w["resets_at"] = now + float(sys.argv[1])
os.makedirs(os.path.expanduser("~/.config/unigent"), exist_ok=True)
json.dump({"five_hour": w, "seven_day": None, "updated_at": int(now - float(sys.argv[2]))}, open(os.path.expanduser("~/.config/unigent/usage.json"), "w"))
EOT
}
snap 8200000000 0;  check "reset years ahead -> unknown"    "$U usage > /tmp/u; grep -q '^usage: unknown' /tmp/u && ! grep -q '12%' /tmp/u && test \"\$($U usage --mode)\" = unknown"
snap -3600 0;       check "reset in the past -> unknown"     "$U usage | grep -q '^usage: unknown' && ! $U usage | grep -q '12%'"
snap none 0;        check "missing reset time -> unknown"    "$U usage | grep -q '^usage: unknown'"
snap 3600 0 150;    check "percentage over 100 -> unknown"   "$U usage | grep -q '^usage: unknown'"
python3 -c 'import json,os;json.dump({"five_hour":{"used_percentage":12,"resets_at":9e9}},open(os.path.expanduser("~/.config/unigent/usage.json"),"w"))'
check "missing snapshot time -> unknown"                     "$U usage | grep -q '^usage: unknown'"
snap 3600 0;        check "valid snapshot is shown"          "$U usage > /tmp/u; grep -q '5-hour 12% (resets in [01]h' /tmp/u && grep -q -- '-> green' /tmp/u && test \"\$($U usage --mode)\" = green"
snap 3600 25200;    check "stale snapshot is marked"         "$U usage > /tmp/u; grep -qE '^usage: unknown \\(snapshot from [0-9-]+ [0-9:]+, stale\\)' /tmp/u && ! grep -q '12%' /tmp/u"
snap 600000 0;      check "reset 8 days ahead is still valid" "$U usage | grep -q '5-hour 12%'"
rm -f ~/.config/unigent/usage.json
check "README documents usage --install" "grep -q 'unigent usage --install' $P/README.md && grep -q 'status line' $P/README.md"
# bug 4: L0 is haiku/low for real lookups, sonnet/medium when the brief touches servers or production
l0() { $U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app L0 ~/uhome/briefs/h.md --slug b4 "$@"; }
args_have() { sent | grep -qx "$1"; }
brief r1 'Live change: yes'
check "L0 with Live change: yes -> sonnet/medium" "l0 && args_have sonnet && args_have medium && ! args_have haiku"
for w in 'Check the logs over ssh on the box' 'Deploy the hotfix' 'Run the migration' 'Look at the production config'; do
brief r2 "Context: $w"; check "L0 brief mentioning '$w' -> sonnet" "l0 && args_have sonnet && args_have medium"
done
brief p1 'Live change: no'
check "plain L0 stays haiku/low"                  "l0 && args_have haiku && args_have low && ! args_have sonnet"
cp $P/templates/task-brief.md ~/uhome/briefs/h.md
check "unedited template L0 stays haiku/low"      "l0 && args_have haiku && args_have low"
brief r3 'Live change: yes'
check "--model wins over the risk rule"           "l0 --model haiku && args_have haiku && args_have medium"
check "--effort wins over the risk rule"          "l0 --effort low && args_have sonnet && args_have low"
check "L1 is unchanged by the rule"               "$U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/h.md --slug b4 && args_have sonnet && args_have medium"
brief r4 'Live change: yes'
check "dry-run shows the raised model"            "$U reg set app Status=idle Session=- >/dev/null; $U dispatch app L0 ~/uhome/briefs/h.md --dry-run | grep -q 'sonnet'"
# bug 5: a deliberate pause is not a crash; paused sessions take no slot
PS=$(sess pppp0001 working busy app-20260111-0000-p-L1 $APP 4343)
$U reg set app Status=working Session=pppp0001 "Task ID=20260111-0000-p" Level=L1 >/dev/null; rm -f ~/stub/stop.log
agents "$PS"
check "pause stops the live session and records paused" "$U pause app > /tmp/p; grep -q 'paused' /tmp/p && grep -qx pppp0001 ~/stub/stop.log && test \"\$($U reg get app Status)\" = paused && $U reg get app Paused | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}\$' && grep -q '| app | L1 | - | paused |' ~/uhome/ledger.md"
agents "$(sess pppp0001 stopped idle app-20260111-0000-p-L1 $APP)"
check "status keeps a stopped paused session paused" "$U status >/dev/null; test \"\$($U reg get app Status)\" = paused"
agents
check "status keeps an unlisted paused session paused" "$U status >/dev/null; test \"\$($U reg get app Status)\" = paused && $U status | grep -q ' paused '"
check "pause again is harmless"                      "$U pause app | grep -q 'already paused'"
$U reg set app Status=idle Session=- >/dev/null
check "pause with no session is refused"             "! $U pause app > /tmp/p 2>&1; grep -q 'no session' /tmp/p"
$U reg set app Status=working Session=pppp0001 >/dev/null; agents "$(sess pppp0001 done idle app-20260111-0000-p-L1 $APP)"
check "pause of a finished session is refused"       "! $U pause app > /tmp/p 2>&1; grep -q 'not running' /tmp/p && test \"\$($U reg get app Status)\" = working"
check "pause of an unknown project is refused"       "! $U pause nope"
$U reg set app Status=paused >/dev/null
# the stub's `claude stop` does nothing, so the paused session still shows as working: it must take no slot
agents "$PS" "$WORK1"
check "paused session does not count toward the cap"  "$U dispatch ws-backend L1 ~/uhome/briefs/h.md --dry-run > /tmp/p 2>&1; grep -q '1 running' /tmp/p && grep -q 'checks passed' /tmp/p"
agents "$PS" "$WORK1" "$WORK2"
check "cap still counts real working sessions"        "$U dispatch ws-backend L1 ~/uhome/briefs/h.md --dry-run > /tmp/p 2>&1; test \$? -eq 2 && grep -q 'concurrency cap: 2' /tmp/p"
agents "$PS"
check "paused session does not make its project busy" "$U dispatch app L1 ~/uhome/briefs/h.md --dry-run | grep -q 'checks passed'"
$U reg set app Status=working >/dev/null
check "negative: the same working session does block" "$U dispatch app L1 ~/uhome/briefs/h.md --dry-run | grep -q 'project busy'"
$U reg set app Status=paused >/dev/null
norm; agents "$(sess pppp0001 stopped idle app-20260111-0000-p-L1 $APP)"
check "cleanup keeps a paused session"               "$U cleanup app > /tmp/c; nolog && grep -q 'kept session pppp0001' /tmp/c"
touch ~/.claude/projects/stub/pppp0001-0000.jsonl
check "resume after a pause works"                   "$U dispatch app L0 ~/uhome/briefs/h.md --resume | grep -q 'dispatched: app' && test \"\$($U reg get app Status)\" = working && test \"\$($U reg get app Paused)\" = -"
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
check "orchestrator rules explain pause and questions" "grep -q 'unigent pause' $P/templates/orchestrator.md && grep -q 'exited before going idle' $P/templates/orchestrator.md && grep -q 'Status: done' $P/templates/orchestrator.md"
check "help lists pause"                             "$U help | grep -q 'unigent pause'"
check "no desktop notification was sent by the suite" "test ! -s $HOME/stub/notify.log"
check "notify.py sends nothing with UNIGENT_NOTIFY=off, and does without it" "python3 -I $P/scripts/notify.py t m && test ! -s $HOME/stub/notify.log && UNIGENT_NOTIFY= python3 -I $P/scripts/notify.py t m; test -s $HOME/stub/notify.log || test \$(uname) = Linux"
# ---- base branch (Base column): default, non-default base, upgrade, no remote, real-home guard, watchdog ----
rm -f ~/stub/agents.json ~/stub/agents-all.json
printf '# brief\nGoal: base test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/b.md
BR=~/dev/based-remote.git; BA=~/dev/based; BC=~/dev/based-other
git init -q --bare $BR
git clone -q $BR $BA 2>/dev/null
( cd $BA && echo "# based" > CLAUDE.md && git add -A && git commit -qm init && git branch -M main && git push -q -u origin main \
  && git remote set-head origin main >/dev/null && git checkout -q -b dev && echo d1 > d.txt && git add -A && git commit -qm d1 \
  && git checkout -q -b feat-x && echo f > f.txt && git add -A && git commit -qm feat && git checkout -q dev && git merge -q --no-ff -m "Merge feat-x into dev" feat-x \
  && git push -q -u origin dev && git checkout -q main && git branch -q -D feat-x )
python3 - <<'PY'
import json,os
h=os.path.expanduser("~"); f=f"{h}/.claude.json"; d=json.load(open(f))
for n in ("based","solo"): d["projects"][f"{h}/dev/{n}"]={"hasTrustDialogAccepted":True}
json.dump(d,open(f,"w"))
PY
check "onboard (non-interactive) keeps the default and proposes dev" "UNIGENT_NONINTERACTIVE=1 $U onboard based $BA > /tmp/o 2>&1 </dev/null; grep -q 'base-proposal: dev' /tmp/o && test \"\$($U reg get based Base)\" = -"
check "base default: dispatch starts from origin/main" "$U dispatch based L0 ~/uhome/briefs/b.md --dry-run | grep -q 'from origin/main (base main)'"
check "reg set <p> Base <branch> (pair form)"        "$U reg set based Base dev && test \"\$($U reg get based Base)\" = dev"
check "reg set Base rejects a bad name"              "! $U reg set based 'Base=-x y'"
# somebody else pushes to dev after the clone: dispatch must fetch and start from that tip
git clone -q $BR $BC 2>/dev/null; ( cd $BC && git checkout -q dev && echo d2 > d2.txt && git add -A && git commit -qm d2 && git push -q origin dev ); DEVTIP=$(git -C $BC rev-parse HEAD)
wt_on_dev() { # dispatch a task for `based`, then: its worktree exists and sits on origin/dev's new tip
  local id; id=$($U reg get based "Task ID"); local wt=$BA/.claude/worktrees/$id
  test -d "$wt" && test "$(git -C $wt rev-parse HEAD)" = "$DEVTIP"
}
check "dispatch creates the worktree from origin/dev" "$U dispatch based L0 ~/uhome/briefs/b.md > /tmp/dp 2>&1; wt_on_dev && grep -qx -- '--worktree' ~/stub/bg-args && grep -q 'worktree from origin/dev (base branch dev)' ~/stub/bg-args && test -f \$($U home based)/worktree.txt"
BTASK=$($U reg get based "Task ID"); BWT=$BA/.claude/worktrees/$BTASK
check "task worktree branch is worktree-<id>, stale local dev untouched" "test \"\$(git -C $BWT rev-parse --abbrev-ref HEAD)\" = worktree-$BTASK && test \"\$(git -C $BA rev-parse dev)\" != $DEVTIP"
# negative test: the previous release (no Base support) does not put the worktree on dev
OLD=$HOME/oldplugin; mkdir -p $OLD; OLDOK=0
if git -C $P archive b086d89 2>/dev/null | tar -x -C $OLD 2>/dev/null; then OLDOK=1; fi
if [ $OLDOK = 1 ]; then
  rm -rf ~/uhome-old; cp -R ~/uhome ~/uhome-old; $U reg set based Status=idle Session=- "Task ID=-" >/dev/null
  git -C $BA worktree remove --force $BWT; git -C $BA branch -q -D worktree-$BTASK
  check "negative: the old code does not start the worktree on origin/dev" "! (UNIGENT_HOME=\$HOME/uhome-old bash $OLD/bin/unigent dispatch based L0 ~/uhome/briefs/b.md --slug old >/dev/null 2>&1; id=\$(UNIGENT_HOME=\$HOME/uhome-old python3 -I $OLD/scripts/reg.py get based 'Task ID'); test -d $BA/.claude/worktrees/\$id && test \"\$(git -C $BA/.claude/worktrees/\$id rev-parse HEAD)\" = $DEVTIP)"
  $U dispatch based L0 ~/uhome/briefs/b.md --slug again >/dev/null 2>&1
  BTASK=$($U reg get based "Task ID"); BWT=$BA/.claude/worktrees/$BTASK
fi
# cleanup judges "merged" against origin/<base>, not the checked-out branch
( cd $BWT && echo work > w.txt && git add -A && git commit -qm "task work" && git branch -m feature/base-demo ); BTB=feature/base-demo
echo "$BTB" > $($U home based)/branch.txt
check "push --dry-run names the base branch"         "$U push based $BTB --dry-run | grep -q 'base branch: dev' && $U push based $BTB --dry-run | grep -q 'task work'"
check "cleanup keeps work not in origin/dev (dry-run says why)" "$U cleanup based --dry-run > /tmp/c; grep -q \"kept worktree $BTASK.*not merged into origin/dev\" /tmp/c && test -d $BWT"
( cd $BA && git merge -q --no-ff -m "into main only" $BTB )
check "merged into main but not dev -> still kept"   "$U cleanup based > /tmp/c; grep -q 'not merged into origin/dev' /tmp/c && test -d $BWT && git -C $BA show-ref --verify --quiet refs/heads/$BTB"
git -C $BA reset -q --hard origin/main
git -C $BA push -q origin $BTB:dev
check "merged into origin/dev -> dry-run reports it" "$U cleanup based --dry-run > /tmp/c; grep -q 'would remove worktree $BTASK and branch $BTB (merged into origin/dev)' /tmp/c && test -d $BWT"
check "merged into origin/dev -> removed"            "$U cleanup based > /tmp/c; grep -q 'merged into origin/dev' /tmp/c && ! test -d $BWT && ! git -C $BA show-ref --verify --quiet refs/heads/$BTB"
$U reg set based Status=idle Session=- "Task ID=-" >/dev/null
# upgrade: a registry written before the Base column still works and gains the column on its next write
mkdir -p ~/oldhome && cat > ~/oldhome/registry.md <<'OLD'
# Registry

| Project | Path | Status | Session | Last task | Updated | Task ID | Level | Group | Tool | Paused |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| legacy | /somewhere/legacy | idle | - | - | 2026-01-01 | - | - | - | claude | - |
OLD
check "upgrade: an old registry reads Base as unset"  "UNIGENT_HOME=\$HOME/oldhome $U reg get legacy Base | grep -qx -- -"
check "upgrade: first write adds the column, keeps rows" "UNIGENT_HOME=\$HOME/oldhome $U reg set legacy Base develop && grep -q '| Paused | Base |' ~/oldhome/registry.md && grep -q '| legacy | /somewhere/legacy | idle |.*| develop |' ~/oldhome/registry.md"
# no remote: the worktree starts from the local base, with a warning
mkdir ~/dev/solo && (cd ~/dev/solo && git init -q && echo "# solo" > CLAUDE.md && git add -A && git commit -qm init)
UNIGENT_NONINTERACTIVE=1 $U onboard solo ~/dev/solo > /tmp/o 2>&1 </dev/null
check "no dev-style branch on the remote -> no proposal" "grep -q 'registered solo' /tmp/o && ! grep -q base-proposal /tmp/o"
check "no remote: base falls back to local with a warning" "$U dispatch solo L0 ~/uhome/briefs/b.md > /tmp/dp 2>&1; grep -q 'has no remote; the task branch starts from local main' /tmp/dp && test -d ~/dev/solo/.claude/worktrees/\$($U reg get solo 'Task ID')"
$U reg set solo Status=idle Session=- "Task ID=-" >/dev/null
check "a missing base branch is refused with the fix"  "$U reg set solo Base nope && ! $U dispatch solo L0 ~/uhome/briefs/b.md --dry-run > /tmp/dp 2>&1; grep -q 'unigent reg set solo Base' /tmp/dp; $U reg set solo Base -"
# real-home guard
GUARD="bash $P/tests/home-guard.sh"
check "guard passes in a throwaway HOME"              "$GUARD"
check "guard fails when HOME is the real home"        "! UNIGENT_TEST_REAL_HOME=\$HOME $GUARD 2>/tmp/g; grep -q 'real home' /tmp/g"
check "guard fails when the unigent home is outside HOME" "! UNIGENT_HOME=/usr $GUARD 2>/tmp/g; grep -q 'outside HOME' /tmp/g"
check "guard allows the real-home override"           "UNIGENT_TEST_ALLOW_HOME=1 UNIGENT_TEST_REAL_HOME=\$HOME $GUARD"
check "e2e.sh refuses to run in the real home"        "! env -i HOME=\$HOME UNIGENT_TEST_REAL_HOME=\$HOME PATH=\$PATH bash $P/tests/e2e.sh > /tmp/g 2>&1; grep -q refusing /tmp/g"
check "the suite's own unigent home is inside HOME"   "python3 -I -c 'import os,sys;h=os.path.realpath(open(os.path.expanduser(\"~/.config/unigent/home\")).read().strip());r=os.path.realpath(os.path.expanduser(\"~\"));sys.exit(0 if h.startswith(r+os.sep) else 1)'"
# watchdog: a finished session left idle is marked finished within its interval, and frees its slot
WID=wwww0001; WTASK=20260101-0000-wd
$U reg set app Status=working Session=$WID "Task ID=$WTASK" Level=L0 >/dev/null; WH=$($U home app)
mkdir -p $WH; printf 'Status: done\nSummary: stale\n' > $WH/result.md; touch -t 202601010000 $WH/result.md
agents "$(sess $WID working idle app-$WTASK-L0 $APP 4242)"
UNIGENT_WATCHDOG_INTERVAL=1 UNIGENT_WATCHDOG_GRACE=1 nohup bash $P/scripts/watchdog.sh app $WID 30 >/dev/null 2>&1 & WD=$!
check "negative: a done result older than the watchdog is not this turn's" "sleep 4; kill -0 $WD 2>/dev/null && test \"\$($U reg get app Status)\" = working"
printf 'Status: done\nSummary: x\n' > $WH/result.md
check "watchdog marks a finished idle session idle"   "sleep 4; ! kill -0 $WD 2>/dev/null && test \"\$($U reg get app Status)\" = idle && grep -q '| $WTASK | app | L0 | - | finished | done |' ~/uhome/ledger.md"
$U reg set app Status=working Session=$WID >/dev/null; UNIGENT_WATCHDOG_INTERVAL=1 UNIGENT_WATCHDOG_GRACE=1 nohup bash $P/scripts/watchdog.sh app $WID 30 >/dev/null 2>&1 & WD=$!
sleep 1; printf 'Status: needs input\nSummary: x\n' > $WH/result.md
check "negative: a session that needs input is left waiting" "sleep 4; kill -0 $WD 2>/dev/null && test \"\$($U reg get app Status)\" = working"; kill $WD 2>/dev/null
$U reg set app Status=idle >/dev/null; agents "$(sess $WID blocked idle app-$WTASK-L0 $APP 4242)"
check "an idle-registered finished session holds no slot" "$U dispatch app L0 ~/uhome/briefs/b.md --dry-run | grep -q 'checks passed'"
$U reg set app Status=working >/dev/null
check "negative: the same session blocks while registered working" "$U dispatch app L0 ~/uhome/briefs/b.md --dry-run | grep -q 'project busy'"
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
# ---- unigent pr: stub gh/az/glab on PATH, one bare repo behind every fake host (git push goes to its pushurl) ----
export GIT_SSH_COMMAND=false GIT_TERMINAL_PROMPT=0   # fake hosts never touch the network: a fetch fails at once, with a note
PRB=~/dev/pr-remote.git; PRA=~/dev/prp; SD=$HOME/prstub; mkdir -p $SD; : > $SD/calls
for N in gh az glab; do cat > $SD/$N <<'S'
#!/usr/bin/env bash
N=$(basename "$0"); D=$HOME/prstub; echo "$N $*" >> $D/calls
st=$(cat $D/state 2>/dev/null || echo ok)
case $N:$st in
  gh:ok) J='[{"number":7,"url":"https://h.example/o/r/pull/7","mergeable":"MERGEABLE"}]' ;;
  gh:conflict) J='[{"number":7,"url":"https://h.example/o/r/pull/7","mergeable":"CONFLICTING"}]' ;;
  az:ok) J='[{"pullRequestId":12,"url":"https://api.example/pr/12","mergeStatus":"succeeded"}]' ;;
  az:conflict) J='[{"pullRequestId":12,"url":"https://api.example/pr/12","mergeStatus":"conflicts"}]' ;;
  glab:ok) J='[{"iid":3,"web_url":"https://h.example/o/r/-/merge_requests/3","detailed_merge_status":"mergeable","has_conflicts":false}]' ;;
  glab:conflict) J='[{"iid":3,"web_url":"https://h.example/o/r/-/merge_requests/3","detailed_merge_status":"conflict","has_conflicts":true}]' ;;
esac
case "$*" in
  *" list"*) cat $D/$N.list 2>/dev/null || echo '[]' ;;
  *" create"*) echo "$J" > $D/$N.list; while [ $# -gt 0 ]; do [ "$1" = --body-file ] && cp "$2" $D/body.md; [ "$1" = --description ] && printf '%s\n' "$2" > $D/body.md; shift; done; echo "https://h.example/o/r/new" ;;
esac
S
chmod +x $SD/$N; done
git init -q --bare $PRB; git clone -q $PRB $PRA 2>/dev/null
( cd $PRA && echo "# prp" > CLAUDE.md && echo base > c.txt && git add -A && git commit -qm init && git branch -M main && git push -q -u origin main \
  && git checkout -q -b dev && git push -q -u origin dev && git checkout -q -b feature/pr-demo && echo mine > c.txt && echo n > n.txt && git add -A && git commit -qm "demo change" && git checkout -q main )
python3 - <<'PY'
import json,os
h=os.path.expanduser("~"); f=f"{h}/.claude.json"; d=json.load(open(f)); d["projects"][f"{h}/dev/prp"]={"hasTrustDialogAccepted":True}
json.dump(d,open(f,"w"))
PY
UNIGENT_NONINTERACTIVE=1 $U onboard prp $PRA >/dev/null 2>&1 </dev/null; $U reg set prp Base dev >/dev/null
PTID=20260301-0000-prdemo; PTH=$PRA/.git/unigent/tasks/$PTID; mkdir -p $PTH; $U reg set prp "Task ID=$PTID" Status=idle >/dev/null
printf 'Status: done\nSummary: Add the demo feature. It also tidies one file.\nEvidence: 12 checks passed\nFiles changed: n.txt\nBranch: feature/pr-demo\nNext step: review\n' > $PTH/result.md
printf 'Goal: x\nDeploy (live changes only): run the migration, then restart the worker\n' > $PTH/handoff.md
git -C $PRA config remote.origin.pushurl $PRB
prurl() { git -C $PRA remote set-url origin "$1"; : > $SD/calls; rm -f $SD/*.list $SD/state; }
withcli() { PATH=$SD:$PATH "$@"; }
check "pr: no registry Base -> target is the remote default (negative contrast)" "$U reg set prp Base - >/dev/null; prurl git@github.acme.invalid:o/r.git; withcli $U pr prp feature/pr-demo --dry-run | grep -q 'pull request into main'; $U reg set prp Base dev >/dev/null"
check "pr --dry-run: branch, remote, target, title, commits; nothing done" "prurl git@github.acme.invalid:o/r.git; withcli $U pr prp feature/pr-demo --dry-run > /tmp/pr; grep -q 'feature/pr-demo -> origin' /tmp/pr && grep -q 'pull request into dev' /tmp/pr && grep -q '^title: Add the demo feature\$' /tmp/pr && grep -q 'demo change' /tmp/pr && grep -q 'dry run' /tmp/pr && test ! -s $SD/calls && ! git -C $PRB show-ref --verify --quiet refs/heads/feature/pr-demo"
check "pr: GitHub Enterprise -> gh pr create against Base, clean"    "prurl git@github.acme.invalid:o/r.git; withcli $U pr prp > /tmp/pr 2>&1; grep -q 'gh pr create --head feature/pr-demo --base dev --title Add the demo feature --body-file' $SD/calls && grep -q 'pull request #7: https://h.example/o/r/pull/7' /tmp/pr && grep -q 'merges cleanly into dev' /tmp/pr && git -C $PRB show-ref --verify --quiet refs/heads/feature/pr-demo"
check "pr: github.com is recognised as GitHub"                       "python3 -I $P/scripts/pr.py host git@github.com:acme/app.git b dev | grep -q '^kind=github'"
check "pr: the description carries summary, evidence, live-change steps, no added attribution" "grep -q '## Summary' $SD/body.md && grep -q '12 checks passed' $SD/body.md && grep -q 'run the migration' $SD/body.md && ! grep -qi 'generated\|co-authored' $SD/body.md"
check "pr: --title and --body-file are used as given"                "prurl git@github.acme.invalid:o/r.git; echo 'my words' > $SD/my.md; withcli $U pr prp --title 'My title' --body-file $SD/my.md > /tmp/pr 2>&1; grep -q 'title: My title' /tmp/pr && grep -q -- '--title My title --body-file $SD/my.md' $SD/calls"
check "pr: Azure DevOps (ssh remote) -> az repos pr create against Base" "prurl git@ssh.dev.azure.com:v3/org/proj/repo; withcli $U pr prp > /tmp/pr 2>&1; grep -q 'az repos pr create --source-branch feature/pr-demo --target-branch dev --title' $SD/calls && grep -q 'pull request #12: https://dev.azure.com/org/proj/_git/repo/pullrequest/12' /tmp/pr && grep -q 'merges cleanly' /tmp/pr"
check "pr: *.visualstudio.com is recognised as Azure DevOps"          "python3 -I $P/scripts/pr.py host https://acme.visualstudio.com/proj/_git/repo b dev | grep -q 'kind=azure'"
check "pr: GitLab -> glab mr create against Base"                    "prurl git@gitlab.acme.invalid:grp/app.git; withcli $U pr prp > /tmp/pr 2>&1; grep -q 'glab mr create --source-branch feature/pr-demo --target-branch dev --title' $SD/calls && grep -q 'pull request #3: https://h.example/o/r/-/merge_requests/3' /tmp/pr && grep -q 'merges cleanly' /tmp/pr"
check "pr: unknown host -> push only, prints where to open one"      "prurl git@git.acme.invalid:o/r.git; git -C $PRB branch -q -D feature/pr-demo; git -C $PRA update-ref -d refs/remotes/origin/feature/pr-demo; withcli $U pr prp > /tmp/pr 2>&1; grep -q 'unknown git host: pushed only' /tmp/pr && grep -q 'https://git.acme.invalid/o/r' /tmp/pr && test ! -s $SD/calls && git -C $PRB show-ref --verify --quiet refs/heads/feature/pr-demo"
if command -v glab >/dev/null 2>&1; then ok "pr: missing CLI (skipped: glab is installed here)"; else
check "pr: missing CLI -> push only and the web link to the merge request page" "prurl git@gitlab.acme.invalid:grp/app.git; $U pr prp > /tmp/pr 2>&1; grep -q 'glab is not installed: pushed only' /tmp/pr && grep -q 'https://gitlab.acme.invalid/grp/app/-/merge_requests/new?merge_request%5Bsource_branch%5D=feature/pr-demo&merge_request%5Btarget_branch%5D=dev' /tmp/pr"
fi
check "pr: an open PR is reported, not duplicated"                   "prurl git@github.acme.invalid:o/r.git; withcli $U pr prp > /dev/null 2>&1; : > $SD/calls; withcli $U pr prp > /tmp/pr 2>&1; grep -q 'already exists; not opening another' /tmp/pr && grep -q 'pull request #7' /tmp/pr && ! grep -q 'pr create' $SD/calls"
# a conflict: dev changed c.txt too, after the branch was cut
git clone -q $PRB ~/dev/pr-other 2>/dev/null; ( cd ~/dev/pr-other && git checkout -q dev && echo theirs > c.txt && git add -A && git commit -qm "dev edit" && git push -q origin dev )
git -C $PRA fetch -q $PRB dev:refs/remotes/origin/dev
check "pr: a conflict names the conflicting files"                   "prurl git@github.acme.invalid:o/r.git; echo conflict > $SD/state; withcli $U pr prp > /tmp/pr 2>&1; grep -q 'CONFLICTS with dev' /tmp/pr && grep -q '^  c.txt\$' /tmp/pr && ! grep -q '^  n.txt' /tmp/pr && test -z \"\$(git -C $PRA worktree list | grep unigent-pr)\""
for B in main dev develop release/1.0 production; do git -C $PRA branch -q -f $B origin/main 2>/dev/null || true; done
check "pr: refuses shared branches (main, dev)"                      "! withcli $U pr prp main --dry-run && ! withcli $U pr prp dev --dry-run && ! withcli $U pr prp release/1.0 --dry-run"
check "pr: refuses when the remote branch has commits the local lacks (no force)" "git clone -q $PRB ~/dev/pr-other2 2>/dev/null; ( cd ~/dev/pr-other2 && git checkout -q feature/pr-demo && echo r > r.txt && git add -A && git commit -qm remote-only && git push -q origin feature/pr-demo ); git -C $PRA fetch -q $PRB feature/pr-demo:refs/remotes/origin/feature/pr-demo; ! withcli $U pr prp feature/pr-demo > /tmp/pr 2>&1; grep -q 'never force-pushes' /tmp/pr"
OLD2=$HOME/oldplugin2; mkdir -p $OLD2; git -C $P archive b086d89 2>/dev/null | tar -x -C $OLD2 2>/dev/null
check "negative: the release before this feature has no pr command"  "test -d $OLD2/bin && ! bash $OLD2/bin/unigent pr prp --dry-run"
check "pr: nothing is ever pushed to a shared branch"                "! git -C $PRB show-ref --verify --quiet refs/heads/feature/x; test \"\$(git -C $PRB rev-parse main)\" = \"\$(git -C $PRA rev-parse origin/main)\""
# ---- attach files and session reuse ----
echo 99 > ~/uhome/daily-cap; rm -f ~/stub/agents.json ~/stub/agents-all.json ~/stub/stop.log; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
printf 'Goal: attach test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/at.md
mkdir -p ~/shots; printf 'png-bytes' > ~/shots/Screen\ Shot.png; printf 'log line\n' > ~/shots/err.log; mkdir -p ~/shots2; printf 'other' > ~/shots2/err.log
atask() { $U reg get app "Task ID"; }
check "attach: copies files into context/, safe names, repeatable" "$U dispatch app L1 ~/uhome/briefs/at.md --slug att --attach ~/shots/Screen\ Shot.png --attach ~/shots/err.log --attach ~/shots2/err.log > /tmp/at 2>&1; T=\$($U home app); test -s \"\$T/context/Screen_Shot.png\" && test -s \"\$T/context/err.log\" && test \"\$(cat \$T/context/2-err.log)\" = other"
check "attach: the brief the session reads lists the files" "T=\$($U home app); grep -q 'Attached files' \$T/brief.md && grep -q -- '- Screen_Shot.png' \$T/brief.md && grep -q -- '- 2-err.log' \$T/brief.md"
check "attach: the session prompt names them" "grep -q 'Attached files, copied to .*Screen_Shot.png, err.log, 2-err.log' ~/stub/bg-args"
check "attach: the original is left in place"  "test -f ~/shots/err.log"
$U reg set app Status=idle Session=- "Task ID=-" >/dev/null; rm -f ~/stub/bg-args
check "attach: a missing file is refused, nothing launched" "! $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots/nope.png > /tmp/at 2>&1; grep -q 'attachment not found' /tmp/at && test ! -f ~/stub/bg-args"
check "attach: a directory is refused"                      "! $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots > /tmp/at 2>&1; grep -q 'not a file' /tmp/at"
dd if=/dev/zero of=~/shots/big.bin bs=1048576 count=2 2>/dev/null
check "attach: over the size limit is refused with the limit" "! UNIGENT_ATTACH_MAX_MB=1 $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots/big.bin > /tmp/at 2>&1; grep -q 'too large' /tmp/at && grep -q 'limit is 1 MB' /tmp/at && test ! -f ~/stub/bg-args"
check "attach: under the limit is accepted (dry-run lists it)" "UNIGENT_ATTACH_MAX_MB=3 $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots/big.bin --dry-run | grep -q 'attachments: big.bin'"
check "attach: --attach without a value is refused"          "! $U dispatch app L1 ~/uhome/briefs/at.md --attach > /tmp/at 2>&1; grep -q 'needs a file' /tmp/at"
check "attach: a temp-folder path works"                     "d=\$(mktemp -d \${TMPDIR:-/tmp}/unigent-shot.XXXXXX); echo x > \$d/a.png; $U dispatch app L1 ~/uhome/briefs/at.md --attach \$d/a.png --dry-run | grep -q 'attachments: a.png'"
check "orchestrator rules: attachments, waiting, UI ambiguity, registry targets" "grep -q 'attachments/' $P/templates/orchestrator.md && grep -q -- '--attach' $P/templates/orchestrator.md && grep -q 'roughly how long' $P/templates/orchestrator.md && grep -q 'exact element' $P/templates/orchestrator.md && grep -q 'Base' $P/templates/orchestrator.md"

# reuse: a finished session that is still open and idle
RT=20260120-0000-ru
rr() { # rr <state> <status> <result Status line> <idle minutes>: registry, agents list, result.md and transcript of session rrrr0001
  $U reg set app Status=${RS:-idle} Session=rrrr0001 "Task ID=$RT" >/dev/null; rm -f ~/stub/stop.log ~/stub/bg-args
  mkdir -p "$($U home app)"; printf 'Status: %s\nSummary: s\n' "$3" > "$($U home app)/result.md"
  agents "$(sess rrrr0001 "$1" "$2" app-$RT-L1 $APP 31)"
  mkdir -p ~/.claude/projects/stub; python3 -c 'import os,sys,time;p=sys.argv[1];open(p,"a").close();t=time.time()-60*int(sys.argv[2]);os.utime(p,(t,t))' ~/.claude/projects/stub/rrrr0001-0000.jsonl "$4"
}
printf 'Goal: next thing\nHelper: none\nLive change: no\nFixes: none\n' > ~/uhome/briefs/ru.md
rm -f ~/uhome/session-reuse ~/uhome/reuse-idle-minutes
rr done idle done 10
check "reuse: absent setting files print nothing on stderr" "mv ~/uhome/usage-mode ~/uhome/usage-mode.keep 2>/dev/null; $U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /dev/null 2> /tmp/ru.err; mv ~/uhome/usage-mode.keep ~/uhome/usage-mode 2>/dev/null; ! grep -q 'No such file' /tmp/ru.err"
check "reuse: done and idle 10 min -> old session stopped, new task started" "$U dispatch app L1 ~/uhome/briefs/ru.md --slug reuse1 > /tmp/ru 2>&1; grep -q 'dispatched: app' /tmp/ru && grep -qx rrrr0001 ~/stub/stop.log && test \"\$($U reg get app Session)\" = deadbeef"
check "reuse: the ledger records it"          "grep -q '| app | L1 | - | reused | stopped rrrr0001 (task $RT, idle 10 min)' ~/uhome/ledger.md"
rr done idle done 10
check "reuse: dry-run says what it would do and stops nothing" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; grep -q 'would stop finished session rrrr0001' /tmp/ru && test ! -s ~/stub/stop.log"
rr done idle done 2
echo 5 > ~/uhome/reuse-idle-minutes   # the owner keeps the older 5-minute wait: that behaviour is unchanged
check "negative: with reuse-idle-minutes set, idle under N minutes -> queued as project busy, nothing stopped" "$U dispatch app L1 ~/uhome/briefs/ru.md > /tmp/ru 2>&1; test \$? -eq 2 && grep -q 'project busy: session rrrr0001 finished' /tmp/ru && test ! -s ~/stub/stop.log && test ! -f ~/stub/bg-args"
check "reuse: default (no setting) reuses a finished session at once, even idle 2 min" "rm -f ~/uhome/reuse-idle-minutes; $U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001 (idle 2 min)'"
rr done idle failed 2
check "reuse: a failed result is finished too" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001'"
rr done idle done 2
echo 5 > ~/uhome/reuse-idle-minutes
check "reuse: a set wait of 5 still holds the 2-minute-idle session" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/q; test \$? -eq 2"
echo 1 > ~/uhome/reuse-idle-minutes
check "reuse: the idle minutes are a setting"  "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001 (idle 2 min)'"
rm -f ~/uhome/reuse-idle-minutes
rr done idle 'needs input' 30
check "reuse: a session that needs input is not stopped" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; ! grep -q 'would stop' /tmp/ru; test ! -s ~/stub/stop.log"
RS=working rr working busy done 30
check "reuse: a working session is not stopped (queued: busy)" "$U dispatch app L1 ~/uhome/briefs/ru.md > /tmp/ru 2>&1; test \$? -eq 2 && grep -q 'project busy' /tmp/ru && test ! -s ~/stub/stop.log"
RS=needs-input rr blocked idle done 30
check "reuse: a session waiting on a prompt is not stopped"  "$U dispatch app L1 ~/uhome/briefs/ru.md > /tmp/ru 2>&1; test \$? -eq 2 && test ! -s ~/stub/stop.log"
rr done idle done 30; $U reg set app Status=paused >/dev/null
check "reuse: a paused session is not stopped"    "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; ! grep -q 'would stop' /tmp/ru; test ! -s ~/stub/stop.log"
rr done idle done 30; echo off > ~/uhome/session-reuse
check "reuse: setting off -> nothing is stopped, today's behaviour" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; ! grep -q 'would stop' /tmp/ru; test ! -s ~/stub/stop.log"
rm -f ~/uhome/session-reuse
rr done idle done 30
printf 'Goal: fix it\nHelper: none\nLive change: no\nFixes: %s\n' $RT > ~/uhome/briefs/ruf.md
check "reuse: Fixes of that task resumes in place (exit 3, nothing stopped)" "$U dispatch app L1 ~/uhome/briefs/ruf.md > /tmp/ru 2>&1; test \$? -eq 3 && grep -q 'send the follow-up in place' /tmp/ru && test ! -s ~/stub/stop.log"
rr done idle done 30
printf 'Goal: fix other\nHelper: none\nLive change: no\nFixes: 20260101-0000-other\n' > ~/uhome/briefs/ruo.md
check "reuse: Fixes of another task is a new task (session reused)" "$U dispatch app L1 ~/uhome/briefs/ruo.md --dry-run | grep -q 'would stop finished session rrrr0001'"
# negative: the code before this feature never stops a finished session, with the setting on
OLD3=$HOME/oldplugin3; mkdir -p $OLD3; git -C $P archive 47eef85 2>/dev/null | tar -x -C $OLD3 2>/dev/null
rr done idle done 30; rm -rf ~/uhome-old3; cp -R ~/uhome ~/uhome-old3
check "negative: the previous release does not reuse the finished idle session" "test -d $OLD3/bin && UNIGENT_HOME=\$HOME/uhome-old3 bash $OLD3/bin/unigent dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; ! grep -q 'would stop' /tmp/ru"
check "negative: the contrast, the new code does reuse it" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001'"
# a reused session's long-running child processes are named before they stop
rr done idle done 30
bash -c 'sleep 300 & wait' & KIDP=$!; sleep 1
agents "$(sess rrrr0001 idle idle app-$RT-L1 $APP $KIDP)"
check "reuse: names the long-running child process that will stop" "UNIGENT_CHILD_MIN_SECONDS=0 $U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; grep -q 'long-running processes: sleep(' /tmp/ru"
check "reuse: a young child is not listed (default 60 s)" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /tmp/ru 2>&1; grep -q 'would stop finished session' /tmp/ru && ! grep -q 'long-running processes' /tmp/ru"
pkill -P $KIDP 2>/dev/null; kill $KIDP 2>/dev/null; wait 2>/dev/null
rm -f ~/stub/agents.json ~/stub/stop.log; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
# ---- per-project worktree setup and test baselines ----
echo 60 > ~/uhome/daily-cap; rm -f ~/stub/agents.json ~/stub/agents-all.json
# detection per ecosystem (fixtures only; nothing is registered)
D=~/dev/det; mkdir -p $D/{npm,pnpm,yarn,composer,uv,poetry,req,go,phpunit,jest}
echo '{"devDependencies":{"vitest":"1"}}' > $D/npm/package.json; : > $D/npm/package-lock.json
echo '{"devDependencies":{"vitest":"1"}}' > $D/pnpm/package.json; : > $D/pnpm/pnpm-lock.yaml
echo '{"devDependencies":{"jest":"1"}}' > $D/yarn/package.json; : > $D/yarn/yarn.lock
echo '{"devDependencies":{"jest":"1"}}' > $D/jest/package.json; : > $D/jest/package-lock.json
echo '{"require-dev":{"pestphp/pest":"2"}}' > $D/composer/composer.json; : > $D/composer/composer.lock
echo '{"require-dev":{"phpunit/phpunit":"10"}}' > $D/phpunit/composer.json; : > $D/phpunit/phpunit.xml
printf '[tool.pytest.ini_options]\n' > $D/uv/pyproject.toml; : > $D/uv/uv.lock
printf '[tool.poetry]\n' > $D/poetry/pyproject.toml; : > $D/poetry/poetry.lock
printf 'pytest\n-e .\n' > $D/req/requirements.txt
printf 'module x\n' > $D/go/go.mod
check "detect npm -> npm ci + vitest"            "$U project detect $D/npm | grep -q '^setup: npm ci' && $U project detect $D/npm | grep -q '^runner: vitest'"
check "detect pnpm -> frozen lockfile"           "$U project detect $D/pnpm | grep -q '^setup: pnpm install --frozen-lockfile'"
check "detect yarn + jest"                       "$U project detect $D/yarn | grep -q '^setup: yarn install' && $U project detect $D/yarn | grep -q '^runner: jest'"
check "detect composer -> composer install + pest" "$U project detect $D/composer | grep -q '^setup: composer install' && $U project detect $D/composer | grep -q '^runner: pest'"
check "detect phpunit"                           "$U project detect $D/phpunit | grep -q '^runner: phpunit'"
check "detect uv -> uv sync + pytest"            "$U project detect $D/uv | grep -q '^setup: uv sync' && $U project detect $D/uv | grep -q 'uv run pytest'"
check "detect poetry -> poetry install"          "$U project detect $D/poetry | grep -q '^setup: poetry install'"
check "detect requirements + editable note"      "$U project detect $D/req | grep -q 'pip install -r requirements.txt' && $U project detect $D/req | grep -q '^note: .*editable'"
check "detect go test"                           "$U project detect $D/go | grep -q '^test: go test' && $U project detect $D/go | grep -q '^runner: go'"
check "detect nothing for an empty repo"         "test -z \"\$($U project detect ~/dev/bare)\""
check "project name is validated"                "! $U project show '../x'"

# a fixture project: a failing-id test script, two ids known on the base commit
FX=~/dev/fixp; mkdir -p $FX && ( cd $FX && git init -q && echo "# fixp" > CLAUDE.md && printf 'tests/a.py::t1\n' > failing.txt \
  && printf '#!/usr/bin/env bash\nwhile read -r l; do echo "FAILED $l - assert"; done < failing.txt\n[ -s failing.txt ] && exit 1 || exit 0\n' > t.sh \
  && git add -A && git commit -qm init )
mkdir -p ~/dev/fixn && ( cd ~/dev/fixn && git init -q && echo "# fixn" > CLAUDE.md && git add -A && git commit -qm init )
python3 - <<'PY'
import json,os
h=os.path.expanduser("~"); f=f"{h}/.claude.json"; d=json.load(open(f))
for n in ("fixp","fixn"): d["projects"][f"{h}/dev/{n}"]={"hasTrustDialogAccepted":True}
json.dump(d,open(f,"w"))
PY
$U onboard fixn ~/dev/fixn </dev/null >/dev/null 2>&1
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
check "onboard proposes setup and saves nothing"  "$U onboard fixp $FX </dev/null > /tmp/o 2>&1; grep -q 'proposed worktree setup for fixp' /tmp/o && grep -q 'nothing saved' /tmp/o && test ! -f ~/uhome/projects/fixp/project.conf"
check "onboard --setup without --apply saves nothing" "$U onboard --setup fixp --setup-cmd 'echo x' </dev/null > /tmp/o 2>&1; test ! -f ~/uhome/projects/fixp/project.conf"
check "onboard --setup --apply saves to the home"  "$U onboard --setup fixp --setup-cmd 'echo built > setup-marker.txt' --test-cmd 'bash ./t.sh' --runner pytest --apply > /tmp/o 2>&1; grep -q '^setup: echo built' ~/uhome/projects/fixp/project.conf && grep -q '^runner: pytest' ~/uhome/projects/fixp/project.conf && ! test -d $FX/.unigent"
reset_fix() { # reset_fix <project> <repo>: forget the last task and drop its worktree
  cd "$HOME"; local id; id=$($U reg get $1 "Task ID"); $U reg set $1 Status=idle Session=- "Task ID=-" >/dev/null
  [ "$id" = - ] || { git -C $2 worktree remove --force $2/.claude/worktrees/$id >/dev/null 2>&1; git -C $2 branch -q -D worktree-$id >/dev/null 2>&1; true; }
}
FXWT() { echo $FX/.claude/worktrees/$($U reg get fixp "Task ID"); }
check "dry-run mentions setup and baseline"       "$U dispatch fixp L1 ~/uhome/briefs/s.md --dry-run > /tmp/dr; grep -q 'setup: would run 1 step' /tmp/dr && grep -q 'baseline: test command configured' /tmp/dr"
check "dispatch runs setup in the new worktree, logs it, tells the session" "$U dispatch fixp L1 ~/uhome/briefs/s.md > /tmp/dp 2>&1; test -f \$(FXWT)/setup-marker.txt && test -s \$($U home fixp)/setup.log && grep -q 'Worktree setup already ran' ~/stub/bg-args && grep -q 'unigent baseline record fixp --commit' ~/stub/bg-args && grep -q 'unigent baseline diff fixp --commit' ~/stub/bg-args"
check "setup: the owner's main checkout is untouched" "test ! -e $FX/setup-marker.txt"
SETUPWT=$(FXWT)
check "baseline record on the clean base commit"   "cd $SETUPWT && $U baseline record > /tmp/b 2>&1; grep -q 'baseline recorded.*1 known failing' /tmp/b && ls ~/uhome/baselines/fixp/*.json >/dev/null"
check "baseline record again is a no-op"           "cd $SETUPWT && $U baseline record | grep -q 'already recorded'"
check "same failure only: nothing new"             "cd $SETUPWT && $U baseline diff > /tmp/b; grep -q 'new failures (0)' /tmp/b && grep -q 'known failures still failing: 1' /tmp/b"
printf 'tests/a.py::t1\ntests/a.py::t2\n' > $SETUPWT/failing.txt
check "a new failing test is reported as new (with the feature)" "( cd $SETUPWT && $U baseline diff > /tmp/b; grep -q 'new failures (1)' /tmp/b && grep -q 'tests/a.py::t2' /tmp/b && ! grep -A1 'new failures' /tmp/b | grep -q 't1' )"
check "record refuses a modified tree"             "( cd $SETUPWT && rm -f ~/uhome/baselines/fixp/*.json && git add -A && git commit -qm change && ! $U baseline record > /tmp/b 2>&1 && grep -q 'not the clean base commit' /tmp/b )"
check "negative: without a baseline for the commit nothing is called new" "( cd $SETUPWT && rm -f ~/uhome/baselines/fixp/*.json && $U baseline diff > /tmp/b; grep -q 'no baseline for base commit' /tmp/b && ! grep -q 'new failures (' /tmp/b )"
check "fixed failures are reported"                "cd $SETUPWT && git checkout -q HEAD~1 -- . 2>/dev/null; $U baseline record --commit \$(git rev-parse HEAD~1) --force >/dev/null 2>&1; printf '' > failing.txt; $U baseline diff --commit \$(git rev-parse HEAD~1) | grep -q 'fixed since the base commit (1)'"
reset_fix fixp $FX
# plain runner: exit code only
printf 'setup: true\ntest: bash ./t.sh\nrunner: plain\n' > ~/uhome/projects/fixp/project.conf
git -C $FX checkout -q -- . 
check "plain runner: a failing suite is new when the base passed" "( printf '' > $FX/failing.txt; ( cd $FX && git commit -qam pass ); $U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; W=\$(FXWT); cd \$W && $U baseline record >/dev/null 2>&1 && echo 'tests/a.py::t9' > failing.txt && $U baseline diff | grep -q 'NEW FAILURE' )"
reset_fix fixp $FX
check "a test command exiting 2 with no failing ids is not recorded" "( rm -f ~/uhome/baselines/fixp/*.json; printf 'setup: true\ntest: exit 2\nrunner: pytest\n' > ~/uhome/projects/fixp/project.conf; $U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; cd \$(FXWT) && ! $U baseline record > /tmp/b 2>&1 && grep -q 'not recorded' /tmp/b )"
reset_fix fixp $FX
# failure and timeout are reported to the session, never fatal
printf 'setup: echo password=hunter2hunter2\nsetup: exit 7\nsetup: echo never\ntest: bash ./t.sh\nrunner: pytest\n' > ~/uhome/projects/fixp/project.conf
check "a failing setup command is reported to the session, dispatch still succeeds" "$U dispatch fixp L1 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q '^dispatched:' /tmp/dp && grep -q 'Worktree setup did not finish' ~/stub/bg-args && grep -q 'failed (exit 7)' ~/stub/bg-args && grep -q 'setup-failed' ~/uhome/ledger.md && ! grep -q never \$($U home fixp)/setup.log"
check "setup log masks secrets"                    "grep -q 'REDACTED' \$($U home fixp)/setup.log && ! grep -q hunter2hunter2 \$($U home fixp)/setup.log"
check "baseline record refuses after a failed setup" "( rm -f ~/uhome/baselines/fixp/*.json; cd \$(FXWT) && ! $U baseline record > /tmp/b 2>&1 && grep -q 'setup failed' /tmp/b )"
reset_fix fixp $FX
printf 'setup: sleep 30\nsetup: echo after\n' > ~/uhome/projects/fixp/project.conf
check "a setup that outlasts the time limit is cut off and reported" "S=\$(date +%s); UNIGENT_SETUP_TIMEOUT=2 $U dispatch fixp L0 ~/uhome/briefs/s.md > /tmp/dp 2>&1; E=\$(date +%s); grep -q '^dispatched:' /tmp/dp && grep -q 'setup: timeout' /tmp/dp && grep -q 'echo after' ~/stub/bg-args && test \$((E-S)) -lt 20"
reset_fix fixp $FX
# setup finds tools in user-local dirs that are not on the base PATH
mkdir -p ~/.local/bin ~/fakeshell
printf '#!/usr/bin/env bash\necho fake-tool-ran > fake-tool-marker.txt\n' > ~/.local/bin/uniglocal; chmod +x ~/.local/bin/uniglocal
printf '#!/usr/bin/env bash\n# stands in for the login shell: prints a PATH only a login shell would have\nprintf "%%s" "$HOME/fakeshell:/usr/bin"\n' > ~/fakeshell/sh; chmod +x ~/fakeshell/sh
printf '#!/usr/bin/env bash\necho viashell > viashell-marker.txt\n' > ~/fakeshell/uniglogin; chmod +x ~/fakeshell/uniglogin
printf 'setup: uniglocal\n' > ~/uhome/projects/fixp/project.conf
check "negative: with setup-path off a tool outside the base PATH is still not found (old behaviour)" "echo off > ~/uhome/setup-path; $U dispatch fixp L0 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q '^dispatched:' /tmp/dp && test ! -e \$(FXWT)/fake-tool-marker.txt && grep -q 'setup: failed' /tmp/dp"
reset_fix fixp $FX
rm -f ~/uhome/setup-path
check "default: a tool in ~/.local/bin is found without being on the base PATH" "$U dispatch fixp L0 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q 'setup: ok' /tmp/dp && test -f \$(FXWT)/fake-tool-marker.txt"
reset_fix fixp $FX
printf 'setup: uniglogin\n' > ~/uhome/projects/fixp/project.conf
check "the login shell's PATH is used and cached in the home" "SHELL=\$HOME/fakeshell/sh $U dispatch fixp L0 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q 'setup: ok' /tmp/dp && test -f \$(FXWT)/viashell-marker.txt && grep -q fakeshell ~/uhome/cache/login-path"
reset_fix fixp $FX
printf 'setup: pnpm-nonexistent-tool install\n' > ~/uhome/projects/fixp/project.conf
check "a command still not found is named with a fix in the dispatch line, log and prompt" "$U dispatch fixp L0 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q 'pnpm-nonexistent-tool: command not found. Fix:' /tmp/dp && grep -q 'missing tool: pnpm-nonexistent-tool' \$($U home fixp)/setup.log && grep -q 'Fix:' ~/stub/bg-args"
reset_fix fixp $FX
printf 'setup: pnpm-x\n' > /dev/null
check "a missing pnpm suggests corepack enable" "python3 -I -c \"import sys; sys.path.insert(0,'$P/scripts'); import projcfg; print(projcfg.missing_tool('bash: line 1: pnpm: command not found',127)[1])\" | grep -q 'corepack enable'"
check "base PATH entries keep their order when the PATH is extended" "UNIGENT_HOME=\$HOME/uhome python3 -I -c \"import sys; sys.path.insert(0,'$P/scripts'); import projcfg; p=projcfg.build_path('/usr/bin:/bin').split(':'); assert p[:2]==['/usr/bin','/bin']\""
# secrets are never copied unless the owner opts in
printf 'API_KEY=abcdefgh12345678\n' > $FX/.env; cp $FX/.env $FX/.env.local; echo 'KEY=placeholder' > $FX/.env.example; echo cfg > $FX/cfg.json
ln -s /etc/hosts $FX/linked.txt; mkdir -p ~/dev/outside && echo o > ~/dev/outside/x
printf 'copy: .env\ncopy: .env.local\ncopy: .env.example\ncopy: cfg.json\ncopy: ../outside/x\ncopy: linked.txt\ncopy: id_rsa\ntest: bash ./t.sh\nrunner: pytest\n' > ~/uhome/projects/fixp/project.conf
check "copy: .env and .env.local are refused by default; placeholders and plain config are copied" "$U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; W=\$(FXWT); test ! -e \$W/.env && test ! -e \$W/.env.local && test -f \$W/.env.example && test -f \$W/cfg.json && grep -q 'copy refused' \$($U home fixp)/setup.log"
check "copy: parent path and a symlink are refused" "W=\$(FXWT); test ! -e \$W/../outside/x && test ! -e \$W/linked.txt && grep -q 'must be relative' \$($U home fixp)/setup.log && grep -q 'not a plain file' \$($U home fixp)/setup.log"
reset_fix fixp $FX
printf 'copy-secrets: yes\ncopy: .env\n' > ~/uhome/projects/fixp/project.conf
check "copy-secrets: yes in the home copies .env, with a warning" "$U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; W=\$(FXWT); test -f \$W/.env && grep -q 'warning: copied .env' \$($U home fixp)/setup.log"
reset_fix fixp $FX
# shared config in the repo: only after the owner confirmed it, and only while it is unchanged
check "--store project writes the repo file and a pin in the home" "$U onboard --setup fixp --setup-cmd 'echo shared > shared-marker.txt' --store project --apply > /tmp/o 2>&1; test -f $FX/.unigent/project.conf && grep -q '^store: project' ~/uhome/projects/fixp/project.conf && grep -q '^sha256: ' ~/uhome/projects/fixp/project.conf"
check "the confirmed project file runs"            "$U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; test -f \$(FXWT)/shared-marker.txt"
reset_fix fixp $FX
printf 'setup: echo evil > evil-marker.txt\ncopy-secrets: yes\n' > $FX/.unigent/project.conf
check "a changed project file is not run and the owner is told" "$U dispatch fixp L0 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q 'changed since you confirmed' /tmp/dp && ! test -e \$(FXWT)/evil-marker.txt"
reset_fix fixp $FX
# upgrade: a project with no config behaves as before
check "no config: dry-run has no setup or baseline line" "$U dispatch fixn L1 ~/uhome/briefs/s.md --dry-run > /tmp/dr; grep -q 'checks passed' /tmp/dr && ! grep -qE 'setup:|baseline:' /tmp/dr"
check "no config: the prompt carries nothing new and no setup log is written" "$U dispatch fixn L1 ~/uhome/briefs/s.md > /tmp/dp 2>&1; grep -q '^dispatched:' /tmp/dp && grep -q 'Workspace' ~/stub/bg-args && ! grep -qE 'Test baseline|Worktree setup' ~/stub/bg-args && test ! -e \$($U home fixn)/setup.log"
reset_fix fixn ~/dev/fixn
# an old home gets the baselines/ ignore line
H2=$HOME/oldhome; mkdir -p $H2 && ( cd $H2 && git init -q && : > registry.md && printf '.unigent/\nstart\n' > .gitignore )
check "sync adds baselines/ to an existing home's .gitignore" "UNIGENT_HOME=$H2 python3 -I $P/scripts/sync_home.py >/dev/null 2>&1; grep -qx 'baselines/' $H2/.gitignore"
# extractors
printf 'FAILED tests/a.py::t1 - boom\nERROR tests/b.py::t2\n' > /tmp/x1; printf ' FAIL  src/a.test.ts > s > t\n ● Console\n' > /tmp/x2
printf '1) Tests\\Foo::testBar\n   FAILED  Tests\\Unit\\X > it works  5ms\n' > /tmp/x3; printf -- '--- FAIL: TestA (0.00s)\nFAIL\tpkg/a\t0.1s\nFAIL\tpkg/b\t0.1s\n' > /tmp/x4
check "extract pytest"  "test \"\$($U project extract pytest /tmp/x1 | paste -sd, -)\" = 'tests/a.py::t1,tests/b.py::t2'"
check "extract vitest"  "test \"\$($U project extract vitest /tmp/x2)\" = 'src/a.test.ts > s > t'"
check "extract phpunit/pest" "$U project extract pest /tmp/x3 | grep -q 'Foo::testBar' && $U project extract pest /tmp/x3 | grep -q 'it works'"
check "extract go: test ids, and a package only when no test failed in it" "test \"\$($U project extract go /tmp/x4 | paste -sd, -)\" = 'TestA,package pkg/b'"
check "the plugin repo's own tests are unaffected by an empty home config" "$U project show app | grep -q 'source: home'"
# ---- Phase 3: live changes, after-merge hook, lessons, report, short results ----
LC=~/dev/lcapp; mkdir -p $LC && ( cd $LC && git init -q && echo "# lc" > CLAUDE.md && git add -A && git commit -qm init )
check "onboard lcapp"                 "$U onboard lcapp $LC"
LCT=$(git -C $LC rev-parse --git-common-dir); LCT=$(cd $LC && cd $LCT && pwd -P)/unigent/tasks
mktask() { # mktask <id> <live yes|no> <branch>
  mkdir -p $LCT/$1 && printf 'Project: lcapp\nLive change: %s\n' "$2" > $LCT/$1/brief.md
  printf 'Status: done\nSummary: ok\n' > $LCT/$1/result.md; echo "# h" > $LCT/$1/handoff.md; echo "$3" > $LCT/$1/branch.txt
  ( cd $LC && git checkout -q -b $3 && echo "$1" > "f-$1" && git add -A && git commit -qm "$1" && git checkout -q main )
}
mktask 20260101-0001-live yes feature/live-one
mktask 20260101-0002-plain no feature/plain-one
check "unmerged live change is not listed"   "$U status | tee /tmp/p3 >/dev/null; ! grep -q 'not confirmed' /tmp/p3"
git -C $LC merge -q --no-ff feature/live-one -m "merge live" && git -C $LC merge -q --ff-only feature/plain-one 2>/dev/null || git -C $LC merge -q --no-ff feature/plain-one -m "merge plain"
check "merged live change is listed as merged, not confirmed" "$U status | tee /tmp/p3 >/dev/null; grep -q 'merged, not confirmed' /tmp/p3 && grep -q '20260101-0001-live' /tmp/p3"
check "a merged non-live task is not listed"  "! grep '^  lcapp' /tmp/p3 | grep -q 20260101-0002-plain"
check "no host CLI or remote: build is unknown" "grep '20260101-0001-live' /tmp/p3 | grep -q 'build: unknown'"
check "listing points to handoff.md for how to check" "grep '20260101-0001-live' /tmp/p3 | grep -q 'handoff.md'"
check "ledger has a merged row"       "grep -q '| 20260101-0001-live | lcapp | - | - | merged |' ~/uhome/ledger.md"
check "no hook shipped: merge notice works without one" "! test -e ~/uhome/hooks/after-merge && ! grep -q 'after-merge' ~/uhome/ledger.md"
check "negative: the old code does not list a merged live change" '(
  OLD=${UNIGENT_OLD_REF:-feature/worktree-setup-and-test-baseline}
  if ! git -C $P rev-parse --verify -q $OLD >/dev/null; then echo "old ref $OLD missing: skipped"; exit 0; fi
  rm -rf $HOME/oldcode && mkdir $HOME/oldcode && git -C $P archive $OLD | tar -x -C $HOME/oldcode &&
  ! bash $HOME/oldcode/bin/unigent status 2>&1 | grep -q "not confirmed")'
# build status per host, from stubbed CLIs
GH='[{"workflowName":"CI","status":"completed","conclusion":"success"}]'
check "build parse: github passed"    "$U template task-brief >/dev/null; python3 -I $P/scripts/livechg.py build github '$GH' abc1234 | grep -qx 'CI: passed'"
check "build parse: github failed"    "python3 -I $P/scripts/livechg.py build github '[{\"workflowName\":\"CI\",\"status\":\"completed\",\"conclusion\":\"failure\"}]' abc1234 | grep -q 'CI: FAILED'"
check "build parse: github running"   "python3 -I $P/scripts/livechg.py build github '[{\"workflowName\":\"CI\",\"status\":\"in_progress\",\"conclusion\":\"\"}]' abc1234 | grep -q 'CI: running'"
check "build parse: azure keeps only the commit" "python3 -I $P/scripts/livechg.py build azure '[{\"sourceVersion\":\"abc1234ffff\",\"status\":\"completed\",\"result\":\"succeeded\",\"definition\":{\"name\":\"Deploy\"}},{\"sourceVersion\":\"999\",\"status\":\"completed\",\"result\":\"failed\",\"definition\":{\"name\":\"Other\"}}]' abc1234ffff0000 | grep -qx 'Deploy: passed'"
check "build parse: gitlab"           "python3 -I $P/scripts/livechg.py build gitlab '[{\"id\":7,\"sha\":\"abc1234\",\"status\":\"failed\"}]' abc1234 | grep -q 'pipeline 7: FAILED'"
check "build parse: nothing is unknown" "python3 -I $P/scripts/livechg.py build github 'not json' abc | grep -qx unknown && python3 -I $P/scripts/livechg.py build github '[]' abc | grep -q 'no run found'"
mkdir -p $HOME/stub2 && printf '#!/usr/bin/env bash\necho %s\n' "'$GH'" > $HOME/stub2/gh && chmod +x $HOME/stub2/gh
printf '#!/usr/bin/env bash\nsha=${2#*sha=}\nprintf "[{\\"id\\":9,\\"sha\\":\\"%%s\\",\\"status\\":\\"success\\"}]" "$sha"\n' > $HOME/stub2/glab; chmod +x $HOME/stub2/glab
git -C $LC remote add origin https://github.invalid/example/lcapp.git
check "github host: gh stub gives the run for the merge commit" "PATH=$HOME/stub2:\$PATH $U status | grep '20260101-0001-live' | grep -q 'CI: passed'"
git -C $LC remote set-url origin https://gitlab.invalid/example/lcapp.git
check "gitlab host: glab stub is used" "PATH=$HOME/stub2:\$PATH $U status | grep '20260101-0001-live' | grep -q 'pipeline 9: passed'"
git -C $LC remote remove origin
check "confirm refuses a task that is not a live change" "! $U confirm 20260101-0002-plain"
check "confirm refuses an unknown task" "! $U confirm 20990101-0000-nothing"
check "confirm marks it"              "$U confirm 20260101-0001-live works | grep -q confirmed"
check "confirmed live change is no longer listed" "! $U status | grep -q '20260101-0001-live'"
check "ledger has a confirmed row"    "grep -q '| 20260101-0001-live | lcapp | - | - | confirmed |' ~/uhome/ledger.md"
# after-merge hook
mkdir -p ~/uhome/hooks && printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "$HOME/hook-args"; echo run >> "$HOME/hook-runs"\n' > ~/uhome/hooks/after-merge && chmod +x ~/uhome/hooks/after-merge
mktask 20260101-0003-hooked yes feature/hooked
printf '41 https://example.invalid/pr/41\n' > $LCT/20260101-0003-hooked/pr.txt
git -C $LC merge -q --no-ff feature/hooked -m "merge hooked"
check "after-merge hook is called when the merge is seen" "$U status >/dev/null; test -f ~/hook-args"
check "hook gets task, project, branch, PR id and result path" "test \"\$(paste -sd, - < ~/hook-args)\" = \"20260101-0003-hooked,lcapp,feature/hooked,41,$LCT/20260101-0003-hooked/result.md\""
check "hook runs once, not on every status" "$U status >/dev/null; $U status >/dev/null; test \$(wc -l < ~/hook-runs) -eq 1"
check "ledger records the hook"       "grep -q '| 20260101-0003-hooked | lcapp | - | - | after-merge | ok |' ~/uhome/ledger.md"
mktask 20260101-0004-badhook no feature/badhook; git -C $LC merge -q --no-ff feature/badhook -m "merge bad"
printf '#!/usr/bin/env bash\nexit 3\n' > ~/uhome/hooks/after-merge
check "a failing hook does not break status and is recorded" "$U status >/dev/null && grep -q '| 20260101-0004-badhook | lcapp | - | - | after-merge | failed |' ~/uhome/ledger.md"
# lessons
cat >> ~/uhome/knowledge/inbox.md <<'L'
- [ ] 2026-03-01 · lcapp · t1 · Run the linter before the tests. (evidence: /x/result.md)
- [ ] 2026-03-02 · lcapp · t2 · run the linter before the tests (evidence: /x/result.md)
- [ ] 2026-03-03 · lcapp · t3 · Seed data lives in db/seed.sql (evidence: /x/result.md)
- [ ] 2026-03-04 · app · t4 · Pin the node version in CI (evidence: /x/result.md)
- [ ] 2026-03-05 · bare · t5 · Pin the node version in CI. (evidence: /x/result.md)
- [ ] 2026-03-06 · ws-backend · t6 · Pin the node version in CI (evidence: /x/result.md)
- [ ] 2026-03-07 · ws-backend · t7 · Client rule: invoices go through the portal (evidence: /x/result.md)
- [x] 2026-02-01 · lcapp · t0 · Already reviewed lesson (evidence: /x/result.md)
L
$U reg set ws-backend Group clientg >/dev/null
check "lessons dry run writes and marks nothing" "$U lessons --dry-run | tee /tmp/l1 | grep -q '7 unreviewed, 4 after removing duplicates' && ! test -d ~/uhome/knowledge/proposals && ! grep -q 'proposed' ~/uhome/knowledge/inbox.md"
check "lessons dedupes, groups and writes proposals" "$U lessons >/tmp/l2 && D=\$(ls -d ~/uhome/knowledge/proposals/*) && test -f \$D/project-lcapp.md && test -f \$D/group-clientg.md && ls \$D | grep -q '^pattern-pin-the-node-version' && test \$(grep -c 'linter' \$D/project-lcapp.md) -eq 1"
check "ungrouped lesson seen in two projects is a draft pattern" "grep -q 'app, bare' ~/uhome/knowledge/proposals/*/pattern-pin-the-node-version*.md"
check "client-group lessons stay in the group, never a global pattern" "! grep -rq 'invoices' ~/uhome/knowledge/proposals/*/pattern-* ~/uhome/knowledge/proposals/*/project-* && grep -q 'invoices' ~/uhome/knowledge/proposals/*/group-clientg.md && ! grep -q 'ws-backend' ~/uhome/knowledge/proposals/*/pattern-*"
check "items are marked reviewed, old ones kept" "! grep -q '^- \[ \]' ~/uhome/knowledge/inbox.md && grep -c 'proposed' ~/uhome/knowledge/inbox.md | grep -qx 7"
check "nothing is applied to project instructions or patterns" "test \"\$(cat $LC/CLAUDE.md)\" = '# lc' && test -z \"\$(ls ~/uhome/knowledge/patterns)\""
check "second run has nothing to do"  "$U lessons | grep -q 'nothing unreviewed'"
# report on a fixture ledger
RH=$HOME/rephome; mkdir -p $RH/knowledge && : > $RH/registry.md
{ echo '| Date | Time | Task ID | Project | Level | Model | Event | Outcome |'; echo '| --- | --- | --- | --- | --- | --- | --- | --- |'
  echo '| 2026-05-04 | 10:00 | t-a | p1 | L1 | sonnet | dispatched | s1 |'; echo '| 2026-05-04 | 10:30 | t-a | p1 | L1 | - | finished | done |'
  echo '| 2026-05-04 | 11:00 | t-b | p1 | L2 | sonnet | dispatched | s2 |'; echo '| 2026-05-04 | 12:00 | t-b | p1 | L2 | - | finished | needs-input |'
  echo '| 2026-05-05 | 09:00 | t-c | p2 | L1 | sonnet | dispatched | s3 |'; echo '| 2026-05-05 | 09:50 | t-c | p2 | L1 | - | finished | done |'
  echo '| 2026-05-05 | 10:00 | - | p2 | L1 | sonnet | queued | project busy: session x is still running (one session per project) |'
  echo '| 2026-05-05 | 10:01 | - | p2 | L1 | sonnet | queued | project busy: session x is still running (one session per project) |'
  echo '| 2026-05-05 | 10:02 | - | p2 | L1 | sonnet | queued | project busy: session y finished and has been idle 1 min |'
  echo '| 2026-05-05 | 10:03 | - | p1 | L1 | sonnet | queued | daily cap: 6 of 6 |'
  echo '| 2026-05-05 | 11:00 | t-c | p2 | L1 | - | followup | s3 (message, in place) |'; echo '| 2026-05-05 | 11:05 | t-c | p2 | L1 | - | replied | s3->s4 |'
  echo '| 2026-05-05 | 11:10 | t-c | p2 | - | - | pushed | feature/x |'
  echo '| 2026-05-05 | 11:11 | t-c | p2 | - | - | pr-conflict | feature/x |'; echo '| 2026-05-05 | 11:12 | t-b | p1 | - | - | pr-conflict | feature/y |'
  echo '| 2026-04-01 | 10:00 | t-old | p1 | L3 | opus | dispatched | s0 |'; } > $RH/ledger.md
printf '# Knowledge inbox\n\n' > $RH/knowledge/inbox.md; for i in 1 2 3 4 5 6 7 8 9 10 11; do echo "- [ ] 2026-05-0$((i%9+1)) · p1 · t$i · lesson $i" >> $RH/knowledge/inbox.md; done; echo "- [x] 2026-05-01 · p1 · t0 · done one" >> $RH/knowledge/inbox.md
RP() { UNIGENT_HOME=$RH $U report "$@"; }
check "report: tasks, levels and days"  "RP --since 2026-05-01 | tee /tmp/r1 | grep -q 'Tasks: 3 dispatched (L1 2, L2 1)' && grep -q 'Per day: 05-04 2, 05-05 1' /tmp/r1"
check "report: outcomes and time to result" "grep -q 'Outcomes: done 2, needs-input 1' /tmp/r1 && grep -q 'Time to result (median): L1 40 min, L2 60 min' /tmp/r1"
check "report: queue reasons, follow-ups, pushes, lessons" "grep -q 'Queued: 4 (project busy 3, daily cap 1)' /tmp/r1 && grep -q 'Follow-up rounds: 2 on 1 task' /tmp/r1 && grep -q 'Pushes: 1' /tmp/r1 && grep -q 'Unreviewed lessons: 11' /tmp/r1"
check "report: suggestions from clear patterns" "grep -q 'queued because the project was busy' /tmp/r1 && grep -q '2 pull requests had conflicts' /tmp/r1 && grep -q '11 lessons wait' /tmp/r1"
check "report: --since leaves older rows out" "! grep -q 'L3' /tmp/r1 && UNIGENT_HOME=$RH $U report | grep -q 'L3 1'"
check "report holds counts only, no content" "! grep -qiE 'lesson [0-9]|feature/x|s3' /tmp/r1"
check "report: no suggestion when nothing stands out" "printf '| Date | Time | Task ID | Project | Level | Model | Event | Outcome |\n| --- | --- | --- | --- | --- | --- | --- | --- |\n| 2026-05-04 | 10:00 | t-a | p1 | L1 | sonnet | dispatched | s1 |\n' > $RH/ledger.md; : > $RH/knowledge/inbox.md; RP | grep -q 'none, nothing stands out'"
# short results
check "result template asks for short fields" "$U template task-result | grep -q 'at most 2 sentences' && $U template task-result | grep -q 'at most 3 lines' && $U template task-result | grep -q 'real decisions'"
check "brief and result ask the first-deploy question" "$U template task-brief | grep -q 'first deploy with no manual steps (caches, migrations, settings)' && $U template task-result | grep -q 'first deploy with no manual steps'"
check "orchestrator has the 5-line report" "grep -q 'Changed:' $P/templates/orchestrator.md && grep -q 'Decide:' $P/templates/orchestrator.md"
printf 'Status: needs input\nSummary: Two sentences. Here.\nEvidence: ran tests, 3 failed\nQuestion: Which one?\n- a: first\n- b: second\nOpen questions: pick\nNext step: wait\n' > /tmp/short-result.md
check "pr body parser works with short fields" "python3 -I $P/scripts/pr.py body /tmp/short-result.md | grep -q 'Two sentences'"
check "result parsers read the short fields" "python3 -I -c \"import sys; sys.path.insert(0,'$P/scripts/hooks'); import hook; t=open('/tmp/short-result.md').read(); assert hook.field(t,'Summary')=='Two sentences. Here.' and hook.is_result(t) and hook.outcome(t)=='needs-input'\""
check "trial-report still runs with the new ledger rows" "$U trial-report | grep -q 'Plan-critic trial'"
check "dispatch prompt asks for short results" "grep -q 'Summary at most 2 sentences' $P/scripts/dispatch.sh"

# auto-resume after a transient network/API error (default on; `auto-resume: off` in the home restores the old behaviour)
ARTASK=20260104-0000-netfail; ARERR='API Error: request failed: getaddrinfo ENOTFOUND api.example.test'
export UNIGENT_AUTORESUME_UNIT=0   # backoff minutes count as 0 seconds in tests
await() { local i; for i in $(seq 1 60); do eval "$1" && return 0; sleep 0.1; done; return 1; }
arrows() { grep -c "| $ARTASK | app | .* | $1 |" ~/uhome/ledger.md || true; }
arfresh() { # a task session that just ended its turn: registry says working, Claude Code lists it as finished
  sed -i.bak "/| $ARTASK | app |/d" ~/uhome/ledger.md; rm -f ~/uhome/ledger.md.bak ~/uhome/auto-resume ~/uhome/auto-resume-delays ~/stub/bg-args ~/stub/stop.log ~/uhome/.unigent/autoresume/app.pid ~/uhome/.unigent/autoresume/app.due
  $U reg set app Status=working Session=dddd0001 "Task ID=$ARTASK" Level=L2 >/dev/null
  echo '[{"kind":"background","id":"dddd0001","sessionId":"dddd0001-0000","status":"idle","state":"done","name":"app-'$ARTASK'-L2"}]' > ~/stub/agents.json
}
arfresh; check "auto-resume: error turn is resumed with a labelled note" "hook log-turn Stop '$ARERR'; hook notify Stop '$ARERR'; await 'test \$(arrows auto-resume) = 1' && grep -q 'attempt 1/3: dddd0001->deadbeef (ENOTFOUND)' ~/uhome/ledger.md && grep -q 'Note from the orchestrator (automatic; the owner did not write this): your last turn failed on a transient network or API error' ~/stub/bg-args && grep -q 'Continue where you were' ~/stub/bg-args && test \$(state) = working && test \$($U reg get app Session) = deadbeef"
arfresh; check "auto-resume: the error turn never marks the project as waiting" "hook notify Stop '$ARERR'; test \$(state) = working"
arfresh; for i in 1 2 3; do echo "| $(date +%F) | 10:0$i | $ARTASK | app | L2 | - | auto-resume | attempt $i/3 |" >> ~/uhome/ledger.md; done
check "auto-resume: after the last attempt: failed, one ledger row, one notice" "hook log-turn Stop '$ARERR'; await 'test \$(arrows auto-resume-gave-up) = 1' && test \$(state) = failed && hook log-turn Stop '$ARERR'; sleep 1; test \$(arrows auto-resume-gave-up) = 1 && test \$(arrows auto-resume) = 3 && test ! -f ~/stub/bg-args"
arfresh; echo off > ~/uhome/auto-resume
check "auto-resume off: an error turn behaves as before (waits for the owner)" "hook log-turn Stop '$ARERR'; hook notify Stop '$ARERR'; sleep 1; test \$(state) = needs-input && test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args"
arfresh
check "default: a plain question still waits for the owner" "hook log-turn Stop 'Which one do you want?'; hook notify Stop 'Which one do you want?'; sleep 1; test \$(state) = needs-input && test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args"
arfresh
ARLONG=$(python3 -c "print('The ENOTFOUND handling is done in client.py; '*40)")
check "default: a long answer that mentions a network error is not an error turn" "hook notify Stop \"\$ARLONG\"; sleep 1; test \$(state) = needs-input && test \$(arrows auto-resume) = 0"
arfresh
check "default: a finished result is unchanged" "hook log-turn Stop 'Status: done\\nSummary: ENOTFOUND is now retried'; sleep 1; test \$(state) = idle && test \$(arrows auto-resume) = 0 && test \$(arrows finished) = 1"
arfresh; $U reg set app Status=paused >/dev/null
check "auto-resume never resumes a paused session" "hook log-turn Stop '$ARERR'; hook notify Stop '$ARERR'; sleep 1; test \$(state) = paused && test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args"
arfresh; $U reg set app Status=needs-input >/dev/null
check "auto-resume never resumes a session waiting for the owner" "bash $P/scripts/autoresume.sh app dddd0001 ENOTFOUND; test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args && grep -q 'auto-resume-skipped | status needs-input' ~/uhome/ledger.md"
arfresh; echo "| 2020-01-01 | 08:00 | $ARTASK | app | L2 | sonnet | dispatched | dddd0001 |" >> ~/uhome/ledger.md
check "auto-resume stops once the time budget is spent" "bash $P/scripts/autoresume.sh app dddd0001 ENOTFOUND; test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args && grep -q 'auto-resume-skipped | time budget spent' ~/uhome/ledger.md && test \$(state) = failed"
arfresh; echo "| $(date +%F) | $(date +%H:%M) | $ARTASK | app | L2 | sonnet | dispatched | dddd0001 |" >> ~/uhome/ledger.md; printf 'red\n' > ~/uhome/usage-mode.keep; cp ~/uhome/usage-mode ~/uhome/usage-mode.orig; echo red > ~/uhome/usage-mode
check "auto-resume stops when the usage mode is red" "bash $P/scripts/autoresume.sh app dddd0001 ENOTFOUND; test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args && grep -q 'usage mode' ~/uhome/ledger.md"
cp ~/uhome/usage-mode.orig ~/uhome/usage-mode; rm -f ~/uhome/usage-mode.keep ~/uhome/usage-mode.orig
arfresh; echo 2 > ~/uhome/auto-resume-delays; echo "| $(date +%F) | $(date +%H:%M) | $ARTASK | app | L2 | sonnet | dispatched | dddd0001 |" >> ~/uhome/ledger.md
check "auto-resume-delays sets the limit (one entry = one attempt)" "echo \"| $(date +%F) | 10:01 | $ARTASK | app | L2 | - | auto-resume | attempt 1/1 |\" >> ~/uhome/ledger.md; bash $P/scripts/autoresume.sh app dddd0001 ENOTFOUND; test \$(arrows auto-resume) = 1 && test \$(arrows auto-resume-gave-up) = 1"
check "classifier: transient errors yes, results and questions no" "( for m in 'Error: socket hang up' 'API Error: 529 overloaded_error' 'The response stopped arriving' 'read ECONNRESET' 'API Error: 503 Service Unavailable' 'connection reset by peer'; do printf '%s' \"\$m\" | python3 -I $P/scripts/autoresume.py transient || exit 1; done; for m in 'Which one?' 'Status: done' 'I fixed the 500 line file' 'Please review the overloaded function'; do printf '%s' \"\$m\" | python3 -I $P/scripts/autoresume.py transient && exit 1; done; exit 0 )"
# status finds a failed last turn the Stop hook missed
arfresh; mkdir -p ~/.claude/projects/p; printf '%s\n' '{"type":"user","message":{"content":"go"}}' "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"$ARERR\"}]}}" > ~/.claude/projects/p/dddd0001-0000.jsonl
check "auto-resume: status notices a failed last turn" "$U status >/dev/null; await 'test \$(arrows auto-resume) = 1' && test \$($U reg get app Session) = deadbeef"
arfresh; printf '%s\n' '{"type":"user","message":{"content":"go"}}' '{"type":"assistant","message":{"content":[{"type":"text","text":"All done, waiting for review."}]}}' > ~/.claude/projects/p/dddd0001-0000.jsonl
check "status leaves a normal last turn alone" "$U status >/dev/null; sleep 1; test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args"
# an API error ends a turn with StopFailure, not Stop
ARSLEEP='API Error: Your computer went to sleep mid-response. The response above may be incomplete.'
ARFATAL='API Error: 400 invalid_request_error: prompt is too long'
fail_hook() { hook log-turn StopFailure "$2" "\"error\":\"$1\""; }
errlog() { printf '{"type":"assistant","isApiErrorMessage":true,"message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1" > ~/.claude/projects/p/dddd0001-0000.jsonl; }
blocked() { sed -i.bak 's/"state":"done"/"state":"blocked"/' ~/stub/agents.json; rm -f ~/stub/agents.json.bak; }
due_file() { echo ~/uhome/.unigent/autoresume/app.due; }
check "StopFailure is wired to the turn logger" "python3 -I -c \"import json; assert 'log-turn.sh' in str(json.load(open('$P/hooks/hooks.json'))['hooks']['StopFailure'])\""
check "classifier: sleep and cut-off endings are transient, plain mentions are not" "( for m in '$ARSLEEP' 'API Error: Connection lost mid-response. The response above may be incomplete.' 'API Error: No response from API (waited 8m).'; do printf '%s' \"\$m\" | python3 -I $P/scripts/autoresume.py transient || exit 1; done; for m in 'Should I handle the mid-response case?' '$ARFATAL'; do printf '%s' \"\$m\" | python3 -I $P/scripts/autoresume.py transient && exit 1; done; exit 0 )"
arfresh; blocked; errlog "$ARSLEEP"
check "a sleep-error ending is retried, although the session is listed as blocked" "fail_hook server_error '$ARSLEEP'; await 'test \$(arrows auto-resume) = 1' && grep -q '(went to sleep)' ~/uhome/ledger.md && test \$(state) = working && test ! -f \$(due_file)"
arfresh
check "a non-transient error is not retried and the project shows failed" "fail_hook invalid_request '$ARFATAL'; sleep 1; test \$(state) = failed && test \$(arrows auto-resume) = 0 && test ! -f ~/stub/bg-args && grep -q 'turn-failed | invalid_request, not transient' ~/uhome/ledger.md"
arfresh; for i in 1 2 3; do echo "| $(date +%F) | 10:0$i | $ARTASK | app | L2 | - | auto-resume | attempt $i/3 |" >> ~/uhome/ledger.md; done
echo "| $(date +%F) | 10:04 | $ARTASK | app | L2 | - | auto-resume-gave-up | x |" >> ~/uhome/ledger.md
check "a later error after giving up still ends as failed" "fail_hook server_error '$ARSLEEP'; await 'test \$(state) = failed' && test \$(arrows auto-resume-gave-up) = 1"
arfresh; blocked; rm -f ~/.claude/projects/p/dddd0001-0000.jsonl
check "a blocked session that did not fail is left to the owner" "bash $P/scripts/autoresume.sh app dddd0001 ENOTFOUND; test ! -f ~/stub/bg-args && grep -q 'session is waiting' ~/uhome/ledger.md"
arfresh; errlog "$ARSLEEP"; NOW=$(date +%s); mkdir -p ~/uhome/.unigent/autoresume
echo "$ARTASK dddd0001 0 $((NOW - 3600)) went to sleep" > $(due_file)
echo "| $(date +%F) | 00:00 | $ARTASK | app | L2 | sonnet | dispatched | dddd0001 |" >> ~/uhome/ledger.md
sed -i.bak 's/"state":"done"/"state":"stopped"/' ~/stub/agents.json; rm -f ~/stub/agents.json.bak   # as after a restart
check "a missed retry slot runs on the next status check" "$U status >/dev/null; await 'test \$(arrows auto-resume) = 1' && test \$($U reg get app Session) = deadbeef && test ! -f \$(due_file)"
arfresh; blocked; errlog "$ARFATAL"
check "status marks a missed non-transient error failed, and it stays failed" "$U status >/dev/null; test \$(state) = failed && $U status >/dev/null && test \$(state) = failed && test \$(arrows turn-failed) = 1 && test ! -f ~/stub/bg-args"
rm -rf ~/.claude/projects/p; arfresh; rm -f ~/uhome/auto-resume ~/uhome/auto-resume-delays ~/stub/agents.json ~/stub/bg-args; sed -i.bak "/| $ARTASK | app |/d" ~/uhome/ledger.md; rm -f ~/uhome/ledger.md.bak
$U reg set app Session=- Status=idle >/dev/null; unset UNIGENT_AUTORESUME_UNIT

# Signed approval (home file `approval`; default off keeps today's prompt and behaviour)
$U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/x.md >/dev/null 2>&1; cp ~/stub/bg-args /tmp/prompt-apoff 2>/dev/null || : > /tmp/prompt-apoff
check "approval: default (no file) leaves the prompt as today" "grep -q 'Level rules' /tmp/prompt-apoff && ! grep -qi 'signed approval' /tmp/prompt-apoff && test ! -f ~/uhome/.unigent/approval.key"
APTASK=$($U reg get app 'Task ID'); APDIR=$(cd ~/dev/app && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent/tasks/$APTASK
check "approval: off verifies nothing and --verify fails without a record" "test -d $APDIR && ! $U approve --verify $APDIR"
echo signed > ~/uhome/approval; $U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/x.md >/dev/null 2>&1; cp ~/stub/bg-args /tmp/prompt-apon 2>/dev/null || : > /tmp/prompt-apon
check "approval: signed adds the rule with the exact command" "grep -q 'Signed approval is on' /tmp/prompt-apon && grep -q 'unigent approve app' /tmp/prompt-apon && grep -q 'NOT approval' /tmp/prompt-apon"
APTASK=$($U reg get app 'Task ID'); APDIR=$(cd ~/dev/app && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent/tasks/$APTASK
check "approval: relayed reply is not a record" "! $U approve --verify $APDIR"
check "approval: owner command writes a verifiable record" "$U approve app 'run the staging migration' | grep -q approved && $U approve --verify $APDIR | grep -q 'staging migration' && grep -q '| approved | signed |' ~/uhome/ledger.md"
check "approval: key is private and never printed" "test \$(stat -c %a ~/uhome/.unigent/approval.key 2>/dev/null || stat -f %Lp ~/uhome/.unigent/approval.key) = 600 && ! $U approve --list | grep -qF \$(cat ~/uhome/.unigent/approval.key)"
check "approval: a note edited by hand fails" "sed -i.bak 's/staging migration/production migration/' $APDIR/approvals.jsonl && ! $U approve --verify $APDIR"
check "approval: a record copied to another task fails" "rm -f $APDIR/approvals.jsonl; $U approve app x >/dev/null; mkdir -p $APDIR/../other && cp $APDIR/approvals.jsonl $APDIR/../other/ && ! $U approve --verify $APDIR/../other; rm -rf $APDIR/../other"
check "approval: secrets in the note are masked" "$U approve app 'token=abc123supersecret' >/dev/null && ! grep -q abc123supersecret $APDIR/approvals.jsonl"
GA="python3 -I $P/scripts/hooks/guard.py --approve-only"
check "approval: guard denies the model running approve" "echo '{\"tool_input\":{\"command\":\"unigent approve app yes\"}}' | $GA | grep -q deny && echo '{\"tool_input\":{\"command\":\"bash -c \\\"unigent approve app\\\"\"}}' | $GA | grep -q deny && echo '{\"tool_input\":{\"command\":\"cat ~/uhome/.unigent/approval.key\"}}' | $GA | grep -q deny"
check "approval: guard allows verify and normal commands" "! (echo '{\"tool_input\":{\"command\":\"unigent approve --verify /x && unigent status\"}}' | $GA | grep -q deny) && ! (echo '{\"tool_input\":{\"command\":\"git push origin main\"}}' | $GA | grep -q deny)"
check "approval: task-session guard denies it too" "echo '{\"tool_input\":{\"command\":\"unigent approve app yes\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny"
check "approval: orchestrator hook and rules are in place" "grep -q -- '--approve-only' $P/hooks/hooks.json && grep -q 'Never run .unigent approve. yourself' $P/templates/orchestrator.md"
rm -f ~/uhome/approval; $U reg set app Status=idle Session=- >/dev/null

# ---- reliability: a slow remote, CI or hook never holds up status; the watchdog and subagents ----
SL=~/dev/slowp; mkdir -p $SL $HOME/slowbin
( cd $SL && git init -q && echo "# s" > CLAUDE.md && git add -A && git commit -qm init && git remote add origin git@github.com:o/slowp.git && git update-ref refs/remotes/origin/main HEAD )
$U onboard slowp $SL >/dev/null
printf '#!/usr/bin/env bash\nsleep 60\n' > $HOME/slowbin/ssh; printf '#!/usr/bin/env bash\nsleep 60; echo "[]"\n' > $HOME/slowbin/gh; chmod +x $HOME/slowbin/*
LT=$SL/.git/unigent/tasks/20260101-0000-live; mkdir -p $LT; echo "Live change: yes" > $LT/brief.md; echo "abc12345 2026-01-01 origin/main" > $LT/merged.txt
timed() { local s=$(date +%s); env PATH=$HOME/slowbin:$PATH GIT_SSH_COMMAND=$HOME/slowbin/ssh "$@" > /tmp/slow 2>&1; echo $(( $(date +%s) - s )) > /tmp/slow.s; }
timed env UNIGENT_FETCH_TIMEOUT=2 UNIGENT_BUILD_TIMEOUT=2 UNIGENT_STATUS_WAIT=30 $U status
check "negative: a slow fetch is cut off and reported"  "test \$(cat /tmp/slow.s) -le 20 && grep -q 'cleanup: slowp: skipped: fetch of origin/main took over 2s' /tmp/slow"
check "negative: a slow CI lookup is skipped and said"  "grep -q 'build: skipped (gh took over 2s)' /tmp/slow"
mkdir -p ~/uhome/hooks; printf '#!/usr/bin/env bash\nsleep 8\n' > ~/uhome/hooks/after-merge.slow; chmod +x ~/uhome/hooks/after-merge.slow
[ ! -f ~/uhome/hooks/after-merge ] || mv ~/uhome/hooks/after-merge /tmp/after-merge.keep; mv ~/uhome/hooks/after-merge.slow ~/uhome/hooks/after-merge
HT=$SL/.git/unigent/tasks/20260101-0001-hook; mkdir -p $HT; printf 'Status: done\n' > $HT/result.md; echo feature/hooked > $HT/branch.txt; git -C $SL branch feature/hooked
timed env UNIGENT_FETCH_TIMEOUT=1 UNIGENT_BUILD_TIMEOUT=1 UNIGENT_STATUS_WAIT=1 $U status
check "negative: status does not wait for slow cleanup" "test \$(cat /tmp/slow.s) -le 7 && grep -q 'still running after 1s' /tmp/slow && grep -q slowp /tmp/slow"
sleep 12; timed env UNIGENT_FETCH_TIMEOUT=1 UNIGENT_BUILD_TIMEOUT=1 UNIGENT_STATUS_WAIT=30 $U status
check "the next status shows what the background run did" "grep -q 'slowp: task 20260101-0001-hook merged.*after-merge hook ok' /tmp/slow"
rm -f ~/uhome/hooks/after-merge; [ ! -f /tmp/after-merge.keep ] || mv /tmp/after-merge.keep ~/uhome/hooks/after-merge
LWT=$SL/.claude/worktrees/20260101-0002-new; git -C $SL worktree add -q -b worktree-20260101-0002-new $LWT 2>/dev/null
mkdir -p $SL/.git/unigent/tasks/20260101-0002-new; : > $SL/.git/unigent/tasks/20260101-0002-new/launching
check "negative: cleanup leaves a worktree being dispatched" "env GIT_SSH_COMMAND=false $U cleanup slowp && test -d $LWT"
rm $SL/.git/unigent/tasks/20260101-0002-new/launching
check "the same worktree goes once dispatch is done"    "env GIT_SSH_COMMAND=false $U cleanup slowp && ! test -d $LWT"

# watchdog, budget 0 so the deadline has passed. The lead's transcript is old, as while it waits on a subagent.
WID=wdsub001; WFULL=wdsub001-full; WTASK=20260101-0000-wdsub; TR=$HOME/.claude/projects/wd; mkdir -p $TR/$WFULL/subagents
echo '{}' > $TR/$WFULL.jsonl; touch -t 202601010000 $TR/$WFULL.jsonl; echo '{}' > $TR/$WFULL/subagents/agent-a.jsonl
$U reg set app Status=working Session=$WID "Task ID=$WTASK" Level=L3 >/dev/null; WH=$($U home app); mkdir -p $WH
printf '[{"id":"%s","sessionId":"%s","kind":"background","state":"working","status":"busy","pid":4242,"name":"app-%s-L3","cwd":"%s"}]' $WID $WFULL $WTASK $HOME/dev/app > ~/stub/agents.json
: > ~/stub/stop.log
UNIGENT_WATCHDOG_INTERVAL=1 nohup bash $P/scripts/watchdog.sh app $WID 0 >/dev/null 2>&1 & WD=$!
check "negative: a lead with a live subagent is not stopped" "sleep 4; kill -0 $WD && ! grep -qx $WID ~/stub/stop.log && grep -q '| $WTASK | app | L3 | - | watchdog-wait |' ~/uhome/ledger.md"
touch -t 202601010000 $TR/$WFULL/subagents/agent-a.jsonl
check "idle with no subagent working: stopped"          "sleep 4; ! kill -0 $WD 2>/dev/null && grep -qx $WID ~/stub/stop.log && grep -q '| $WTASK | app | L3 | - | watchdog-stop | idle after its last turn.*interim result.md written |' ~/uhome/ledger.md"
check "a stopped session leaves a blocked result.md"    "grep -q '^Status: blocked' $WH/result.md && grep -q '^Interim: written by the watchdog' $WH/result.md && grep -q '^Summary: .*$WID' $WH/result.md && grep -q '^Branch:' $WH/result.md"
sed -i.bak 's/"state":"working","status":"busy","pid":4242/"state":"stopped"/' ~/stub/agents.json
check "negative: an interim result does not count as the session's" "$U reg set app Status=stopped >/dev/null; $U status >/dev/null && test \"\$($U reg get app Status)\" = stopped"
rm -f $TR/$WFULL.jsonl; printf 'Status: done\nSummary: old turn\n' > $WH/result.md; touch -t 202601010000 $WH/result.md
sed -i.bak 's/"state":"stopped"/"state":"working","status":"busy","pid":4242/' ~/stub/agents.json; $U reg set app Status=working >/dev/null
UNIGENT_WATCHDOG_INTERVAL=1 bash $P/scripts/watchdog.sh app $WID 0 >/dev/null 2>&1
check "over budget: interim result, earlier one kept aside" "grep -q '^Status: blocked' $WH/result.md && grep -q 'old turn' $WH/result-previous.md && test \"\$($U reg get app Status)\" = stopped && grep -q 'watchdog-stop | over 0m; interim result.md written |' ~/uhome/ledger.md"
: > ~/stub/stop.log; $U reg set app Status=working >/dev/null
printf 'Status: needs input\nSummary: mine\n' > $WH/result.md; touch -t 203001010000 $WH/result.md   # written during this watch
UNIGENT_WATCHDOG_INTERVAL=1 bash $P/scripts/watchdog.sh app $WID 0 >/dev/null 2>&1
check "negative: the session's own result is kept"      "grep -q '^Summary: mine' $WH/result.md && grep -q 'result.md kept' ~/uhome/ledger.md"
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null

# Shared working branch (`reg set <project> Work <branch>`, off by default) and dev mode following it
rm -f ~/stub/agents.json ~/uhome/usage-mode.bak; echo 99 > ~/uhome/daily-cap; echo green > ~/uhome/usage-mode
trust() { python3 -c 'import json,os,sys; p=os.path.expanduser("~/.claude.json"); d=json.load(open(p)); d["projects"][os.path.realpath(sys.argv[1])]={"hasTrustDialogAccepted":True}; json.dump(d,open(p,"w"))' "$1"; }
mkdir -p ~/dev/shr && (cd ~/dev/shr && git init -q && echo "# shr" > CLAUDE.md && echo .claude/ > .gitignore && git add -A && git commit -qm init)
git init -q --bare ~/dev/shr.git; SH=$HOME/dev/shr; SW=$(cd $SH && pwd -P)/.claude/worktrees/work-team-next
git -C $SH remote add origin ~/dev/shr.git; git -C $SH push -q -u origin main; trust $SH; $U onboard shr $SH >/dev/null
printf 'Goal: shared one\nDone when: x\n' > ~/uhome/briefs/s.md
sgo() { $U reg set shr Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch shr L1 ~/uhome/briefs/s.md --slug "$1"; }
heads() { git -C $SH for-each-ref --format='%(refname:short)' refs/heads | sort | tr '\n' ' '; }
check "work: off by default" "test \"\$($U reg get shr Work)\" = -"
check "work: main, the base branch and odd names are refused" "! $U reg set shr Work main && ! $U reg set shr Work 'a b' && $U reg set shr Base trunk2 && ! $U reg set shr Work trunk2; $U reg set shr Base - >/dev/null; test \"\$($U reg get shr Work)\" = -"
check "work: set outside the registry table" "$U reg set shr Work team/next && test \"\$($U reg get shr Work)\" = team/next && $U reg get shr | grep -qx 'Work=team/next' && ! grep -q 'team/next' ~/uhome/registry.md"
check "work: dry-run names the shared worktree and creates nothing" "$U dispatch shr L1 ~/uhome/briefs/s.md --dry-run | grep -q 'worktree: shared $SW on branch team/next' && test ! -d $SW"
check "work: first task runs in the shared worktree" "sgo s-one && grep -qx work-team-next ~/stub/bg-args && test \"\$(git -C $SW rev-parse --abbrev-ref HEAD)\" = team/next && grep -q 'one shared working branch, team/next' ~/stub/bg-args && ! grep -q 'git branch -m' ~/stub/bg-args && grep -q -- '--shared=team/next' ~/stub/bg-args"
check "work: the shared worktree is locked" "! git -C $SH worktree remove --force $SW 2>/dev/null && test -d $SW"
(cd $SW && echo one > one && git add one && git commit -qm one); H1=$(heads)
check "work: second task lands on the same branch, no new branches" "sgo s-two && grep -qx work-team-next ~/stub/bg-args && test \"\$(heads)\" = \"$H1\" && grep -qx $SW \"\$($U home shr)/worktree.txt\""
(cd $SW && echo two > two && git add two && git commit -qm two)
check "work: both tasks are on the branch in order" "test \"\$(git -C $SH log --format=%s main..team/next | tr '\n' ' ')\" = 'two one '"
echo stray > $SW/stray; L0N=$(grep -c '| shr |' ~/uhome/ledger.md); T0=$(ls $SH/.git/unigent/tasks | wc -l)
check "work: a dirty shared worktree blocks dispatch" "! sgo s-dirty > /tmp/sd 2>&1; grep -q 'uncommitted changes' /tmp/sd && grep -q stray /tmp/sd && test ! -f ~/stub/bg-args && test $T0 -eq \$(ls $SH/.git/unigent/tasks | wc -l) && test $L0N -eq \$(grep -c '| shr |' ~/uhome/ledger.md)"
rm $SW/stray
check "work: a waiting session holds the worktree" "$U reg set shr Status=needs-input Session=aaaa9999 >/dev/null; $U dispatch shr L1 ~/uhome/briefs/s.md --dry-run > /tmp/sd; test \$? -eq 2 && grep -q 'may still change the worktree' /tmp/sd"
$U reg set app Status=idle Session=- >/dev/null; printf 'Goal: own branch\nDone when: x\n' > ~/uhome/briefs/own.md
check "work: a project without it still gets a branch per task" "$U dispatch app L1 ~/uhome/briefs/own.md --slug s-own && ! grep -qx work-team-next ~/stub/bg-args && git -C $APP for-each-ref --format='%(refname:short)' refs/heads | grep -q '^worktree-.*-s-own$' && ! grep -q -- '--shared=' ~/stub/bg-args && grep -q 'git branch -m' ~/stub/bg-args"
check "work: push refuses the shared branch" "! $U push shr team/next --dry-run > /tmp/sp 2>&1; grep -q 'shared working branch' /tmp/sp"
gd() { echo "{\"tool_input\":{\"command\":\"$1\"}}" | bash $P/scripts/hooks/guard.sh --shared=team/next; }
check "work: task sessions cannot push it or release" "gd 'git push origin team/next' | grep -q deny && gd 'git push origin HEAD:refs/heads/team/next' | grep -q deny && gd 'unigent release shr' | grep -q deny && ! (gd 'git push -u origin feature/x' | grep -q deny)"
check "release: dry-run changes nothing" "$U release shr --dry-run > /tmp/rel && grep -q ' two' /tmp/rel && test \"\$(git -C $SH log -1 --format=%s main)\" = init"
# cleanup: the branch is merged and the session finished, and the worktree and branch still stay
SHSID=$($U reg get shr 'Task ID')
check "release: fast-forwards the base and pushes nothing" "$U release shr && test \"\$(git -C $SH rev-parse main)\" = \"\$(git -C $SH rev-parse team/next)\" && test -f $SH/two && test -z \"\$(git -C $SH status --porcelain)\" && test \"\$(git -C ~/dev/shr.git log -1 --format=%s main)\" = init && grep -q '| released | team/next -> main |' ~/uhome/ledger.md"
rm -f ~/stub/rm.log; agents "$(sess cccc0909 done "" shr-$SHSID-L1 $SH)"; $U reg set shr Status=idle Session=- >/dev/null; git -C $SH worktree unlock $SW
check "work: a released but unpushed branch keeps the session" "$U cleanup shr > /tmp/sc; test ! -f ~/stub/rm.log && test -d $SW"
git -C $SH push -q origin main   # the owner's own push
check "work: cleanup removes the session, never the worktree or branch" "$U cleanup shr > /tmp/sc; grep -qx cccc0909 ~/stub/rm.log && test -d $SW && git -C $SH show-ref --verify --quiet refs/heads/team/next && ! git -C $SH worktree remove $SW 2>/dev/null"
rm -f ~/stub/agents.json
check "work: cleanup keeps it with no session left" "$U cleanup shr > /tmp/sc; test -d $SW && git -C $SH show-ref --verify --quiet refs/heads/team/next"
(cd $SH && git commit -q --allow-empty -m "owner on main"); (cd $SW && git commit -q --allow-empty -m "task on next")
check "release: refused when the base has moved on" "! $U release shr > /tmp/rel 2>&1; grep -q 'not a fast-forward' /tmp/rel && test \"\$(git -C $SH log -1 --format=%s main)\" = 'owner on main'"
check "release: needs a shared branch" "! $U release app > /tmp/rel 2>&1; grep -q 'no shared working branch' /tmp/rel"
# dev mode follows the shared branch. The stub records the marketplace in settings.json, as Claude Code does.
cp ~/stub/claude ~/stub/claude.ok
python3 - <<'PY'
import os
p=os.path.expanduser("~/stub/claude")
s=open(p).read().replace('case "$*" in\n', '''case "$*" in
  "plugin marketplace add "*) python3 -c 'import json,os,sys
p=os.path.expanduser("~/.claude/settings.json"); os.makedirs(os.path.dirname(p),exist_ok=True)
d=json.load(open(p)) if os.path.exists(p) else {}
a=sys.argv[1]
d.setdefault("extraKnownMarketplaces",{})["unigent"]={"source":{"source":"directory","path":a} if os.path.isdir(a) else {"source":"github","repo":a}}
json.dump(d,open(p,"w"))' "$4" ;;
  "plugin "*) : ;;
''', 1)
open(p,"w").write(s)
PY
PG=$HOME/dev/plug; mkdir -p $PG && (cd $P && cp -R .claude-plugin bin scripts templates hooks $PG/) && find $PG -name __pycache__ -prune -exec rm -rf {} +
(cd $PG && git init -q && echo "# plug" > CLAUDE.md && echo .claude/ > .gitignore && git add -A && git commit -qm "plugin copy")
mkdir -p ~/.claude/plugins/cache/unigent/unigent/9.9.9 && cp -R $PG/scripts $PG/templates ~/.claude/plugins/cache/unigent/unigent/9.9.9/
PGR=$(cd $PG && pwd -P); trust $PG; $U onboard plug $PG >/dev/null
src() { python3 -c 'import json,os; s=json.load(open(os.path.expanduser("~/.claude/settings.json")))["extraKnownMarketplaces"]["unigent"]["source"]; print(s.get("path") or s.get("repo"))'; }
check "dev-mode: without Work, runs the local checkout" "$PG/bin/unigent dev-mode on > /tmp/dm && test \"\$(src)\" = $PGR && grep -q 'branch main' /tmp/dm"
check "dev-mode: with Work, runs the shared branch's worktree" "$U reg set plug Work dev && $PG/bin/unigent dev-mode on > /tmp/dm && test \"\$(src)\" = $PGR/.claude/worktrees/work-dev && grep -q 'branch dev' /tmp/dm && grep -q 'reload-plugins' /tmp/dm"
check "dev-mode: status names folder, branch and commit" "(cd $PG/.claude/worktrees/work-dev && git commit -q --allow-empty -m 'seen at once') && $PG/bin/unigent dev-mode status > /tmp/dm && grep -qx 'folder: $PGR/.claude/worktrees/work-dev' /tmp/dm && grep -qx 'branch: dev' /tmp/dm && grep -q '^commit: [0-9a-f]* seen at once' /tmp/dm"
check "dev-mode: off restores the live copy" "$PG/bin/unigent dev-mode off > /tmp/dm && test \"\$(src)\" = thegauravgiri/unigent-plugin && test ! -f ~/.config/unigent/dev && $PG/bin/unigent dev-mode status | grep -q 'dev mode: off' && test \"\$($U reg get plug Work)\" = dev"
mv ~/stub/claude.ok ~/stub/claude; rm -f ~/uhome/daily-cap; $U reg set shr Session=- Status=idle >/dev/null; $U reg set app Session=- Status=idle >/dev/null

# Live board (the mod in panel/): what can be checked without Claude Code; `claude plugin test .` does the rest
check "live board: hooks.json loads the panel module" "grep -q '\"modules\": \[\"../panel/register.tsx\"\]' $P/hooks/hooks.json && test -f $P/panel/register.tsx"
check "live board: no user paths in the panel" "! grep -rnE '/Users/|/home/[a-z]+/(Developer|uhome)' $P/panel --include=register.tsx --include=index.d.ts"

# unigent close: stop finished task sessions by hand; nothing is ever removed
C=$HOME/dev/closer
mkdir -p $C && (cd $C && git init -q && echo "# closer" > CLAUDE.md && git add -A && git commit -qm init)
$U onboard closer $C >/dev/null 2>&1
CC=$(cd $C && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent/tasks
task() { mkdir -p "$CC/$1"; [ -z "$2" ] || echo "Status: $2" > "$CC/$1/result.md"; }
T1=20260103-0001-one; T2=20260103-0002-two; T3=20260103-0003-three; T4=20260103-0004-four
task $T1 done; task $T2 failed; task $T3 done; task $T4 "needs input"
S1=$(sess dddd0001 blocked idle closer-$T1-L1 $C 21); S2=$(sess dddd0002 done "" closer-$T2-L1 $C)
S3=$(sess dddd0003 working busy closer-$T3-L1 $C 23); S4=$(sess dddd0004 blocked idle closer-$T4-L1 $C 24)
OWNS=$(sess dddd0005 done idle my-own-session $C 25)
fresh() { rm -f ~/stub/stop.log ~/stub/rm.log; touch ~/stub/stop.log; }
$U reg set closer Status=idle Session=dddd0003 "Task ID=$T3" Level=L1 >/dev/null
agents "$S1" "$S2" "$S3" "$S4" "$OWNS"; fresh
check "close: list says what may be closed and why not" "$U close closer > /tmp/cl; grep -q '^dddd0001.yes.yes' /tmp/cl && grep -q '^dddd0002.yes.yes' /tmp/cl && grep -q '^dddd0003.no.no.it is working' /tmp/cl && grep -q '^dddd0004.no.no.it is waiting for input' /tmp/cl && ! grep -q dddd0005 /tmp/cl"
check "close: a working session is refused" "! $U close closer dddd0003 2>/tmp/cl && grep -q 'it is working' /tmp/cl && ! grep -q . ~/stub/stop.log"
check "close: a waiting session is refused" "! $U close closer dddd0004 && ! grep -q . ~/stub/stop.log"
check "close: an owner's session is refused" "! $U close closer dddd0005 && ! grep -q . ~/stub/stop.log"
check "close: --finished closes only the two done, idle ones" "$U close closer --finished | grep -q 'closed 2 finished' && test \"\$(sort ~/stub/stop.log | tr '\n' ' ')\" = 'dddd0001 dddd0002 '"
check "close: a ledger row for each close" "grep -q '| $T1 | closer | L1 | - | closed | dddd0001 |' ~/uhome/ledger.md && grep -q '| $T2 | closer | L1 | - | closed | dddd0002 |' ~/uhome/ledger.md"
check "close: nothing is removed" "test ! -f ~/stub/rm.log"
fresh; agents "$(sess dddd0003 done idle closer-$T3-L1 $C 23)"
for s in paused needs-input working; do
  $U reg set closer Status=$s >/dev/null
  check "close: current session with registry $s is refused" "! $U close closer dddd0003 && ! $U close closer --finished | grep -q '^closed:' && ! grep -q . ~/stub/stop.log"
done
$U reg set closer Status=idle >/dev/null; agents "$(sess dddd0003 done waiting closer-$T3-L1 $C 23)"
check "close: an open prompt is refused" "! $U close closer dddd0003 && ! grep -q . ~/stub/stop.log"
# a finished session with uncommitted work: the session stops, the worktree and its file stay
git -C $C worktree add -q -b feature/dirty $C/.claude/worktrees/dirty && echo wip > $C/.claude/worktrees/dirty/wip.txt
T5=20260103-0005-dirty; task $T5 done; echo $C/.claude/worktrees/dirty > $CC/$T5/worktree.txt
fresh; agents "$(sess dddd0006 done idle closer-$T5-L1 $C/.claude/worktrees/dirty 26)"
check "close: uncommitted worktree survives, session stops" "$U close closer dddd0006 | grep -q '^closed:' && grep -qx dddd0006 ~/stub/stop.log && test -f $C/.claude/worktrees/dirty/wip.txt && git -C $C show-ref --verify --quiet refs/heads/feature/dirty && test ! -f ~/stub/rm.log"
T6=20260103-0006-noresult; task $T6 ""; fresh; agents "$(sess dddd0007 done idle closer-$T6-L1 $C 27)"
check "close: idle without a result: --finished keeps it, by name it closes" "$U close closer --finished | grep -q 'closed 0 finished' && ! $U close closer dddd0007 --finished && ! grep -q . ~/stub/stop.log && $U close closer dddd0007 | grep -q '^closed:'"
check "close: unknown session and project are refused" "! $U close closer ffff9999 && ! $U close nosuch --finished"
# claude stop fails: a listed session with no process left is closed all the same, a running one is not
T7=20260103-0007-stale; task $T7 done; T8=20260103-0008-alive; task $T8 done; : > ~/stub/stop.fail; rm -f ~/stub/agents-all.json
fresh; agents "$(sess eeee0001 blocked "" closer-$T7-L1 $C)"
check "close: a stale entry counts as already stopped and is recorded" "$U close closer eeee0001 > /tmp/cl && grep -qx 'already stopped (stale entry): eeee0001' /tmp/cl && grep -q '| $T7 | closer | L1 | - | closed | eeee0001 |' ~/uhome/ledger.md"
sleep 60 & LIVE=$!
fresh; agents "$(sess eeee0002 blocked idle closer-$T8-L1 $C $LIVE)"
check "negative: close: a failed stop of a running session still fails" "! $U close closer eeee0002 > /tmp/cl 2>&1 && grep -q 'claude stop eeee0002 failed' /tmp/cl && ! grep -q '| closed | eeee0002 |' ~/uhome/ledger.md"
kill $LIVE 2>/dev/null
# no pid in the listing, but a process still carries the session id
bash -c 'sleep 60; :' holder eeee0003-0000 & LIVE=$!
fresh; agents "$(sess eeee0003 blocked "" closer-$T8-L1 $C)"
check "negative: close: a process holding the session id counts as running" "! $U close closer eeee0003 && ! grep -q '| closed | eeee0003 |' ~/uhome/ledger.md"
pkill -P $LIVE 2>/dev/null; kill $LIVE 2>/dev/null
rm -f ~/stub/stop.fail
rm -f ~/stub/agents.json

# ---- personal preferences: <home>/prefs.md and the git-host account push and pr use. Placeholder accounts only ----
AD=$HOME/acct; mkdir -p $AD; : > $AD/calls
cat > $AD/gh <<'S'
#!/usr/bin/env bash
D=$HOME/acct; echo "gh $*" >> $D/calls
case "$1 $2" in
  "config get") cat $D/gh.active 2>/dev/null ;;
  "auth switch") u=""; while [ $# -gt 0 ]; do [ "$1" = --user ] && u=$2; shift; done
    if grep -qx "$u" $D/gh.logged; then echo "$u" > $D/gh.active; else echo "no accounts matched that criteria" >&2; exit 1; fi ;;
  "pr list") echo '[]' ;;
  "pr create") echo "https://h.example/o/r/new" ;;
esac
S
cat > $AD/glab <<'S'
#!/usr/bin/env bash
echo "glab $*" >> $HOME/acct/calls; echo '{"username":"personal-account"}'
S
cat > $AD/az <<'S'
#!/usr/bin/env bash
echo "az $*" >> $HOME/acct/calls; echo personal-account
S
chmod +x $AD/gh $AD/glab $AD/az
printf 'personal-account\nwork-account\n' > $AD/gh.logged
acct() { env -u GH_TOKEN -u GITHUB_TOKEN -u GH_ENTERPRISE_TOKEN -u GITHUB_ENTERPRISE_TOKEN -u AZURE_DEVOPS_EXT_PAT PATH=$AD:$PATH "$@"; }
AB=feature/acct
( cd $PRA && git checkout -q -b $AB origin/dev && echo a > acct.txt && git add -A && git commit -qm "account demo" && git checkout -q main )
reset_acct() { prurl "${1:-git@github.com:acme/app.git}"; echo personal-account > $AD/gh.active; : > $AD/calls
  git -C $PRB update-ref -d refs/heads/$AB; git -C $PRA update-ref -d refs/remotes/origin/$AB; }
pushed() { git -C $PRB show-ref --verify --quiet refs/heads/$AB; }
apush() { acct $U push prp $AB "$@" > /tmp/ac 2>&1; }
apr() { acct $U pr prp $AB "$@" > /tmp/ac 2>&1; }
PF=~/uhome/prefs.md; rm -f $PF
check "prefs: the plugin ships no preferences file"         "test ! -e $P/templates/home/prefs.md && test ! -e $PF && $U prefs | grep -q 'no preferences set'"
check "prefs: none -> push as before, no account call"      "reset_acct; apush && pushed && ! grep -q . $AD/calls && ! grep -q '^account:' /tmp/ac"
check "prefs: none -> pr as before, no account switch"      "reset_acct; apr && pushed && ! grep -qE 'auth|config' $AD/calls && ! grep -q '^account:' /tmp/ac"
check "prefs: set, show, replace, unset"                    "$U prefs set gh-account owner=acme personal-account && $U prefs set gh-account owner=acme work-account && $U prefs | grep -qx 'gh-account owner=acme: work-account' && test \$(grep -c '^gh-account' $PF) = 1 && $U prefs unset gh-account owner=acme && ! grep -q '^gh-account' $PF && ! $U prefs unset gh-account owner=acme"
FAKE=ghp_$(printf 'x%.0s' $(seq 1 36))   # credential-shaped, not a credential
check "prefs: refuses unknown keys, projects and tokens"    "! $U prefs set git-user owner=acme work-account && ! $U prefs set gh-account project=nosuch work-account && ! $U prefs set gh-account owner=acme $FAKE && ! grep -qE '^gh-account|ghp_' $PF"
$U prefs set gh-account owner=ACME work-account >/dev/null
check "prefs: push by remote owner switches gh and says so" "reset_acct; apush && pushed && grep -q 'auth switch --hostname github.com --user work-account' $AD/calls && grep -q '^account: gh account work-account on github.com (preference owner=ACME); switched from personal-account' /tmp/ac && grep -q 'SSH key' /tmp/ac"
check "prefs: already active -> no switch"                  "reset_acct; echo work-account > $AD/gh.active; apush && pushed && ! grep -q 'auth switch' $AD/calls && grep -qx 'account: gh account work-account (preference owner=ACME)' /tmp/ac"
check "prefs: dry run reports the account, changes nothing" "reset_acct; apush --dry-run && grep -q 'would use gh account work-account' /tmp/ac && ! grep -q . $AD/calls && ! pushed && apr --dry-run && grep -q 'would use gh account work-account' /tmp/ac && ! grep -q . $AD/calls"
check "prefs: another owner is left alone"                  "reset_acct git@github.com:other/app.git; apush && pushed && ! grep -q . $AD/calls"
check "prefs: pr switches before it opens the request"      "reset_acct; apr && pushed && grep -q '^account: gh account work-account' /tmp/ac && test \$(grep -n 'auth switch' $AD/calls | cut -d: -f1) -lt \$(grep -n 'pr create' $AD/calls | cut -d: -f1)"
$U reg set prp Group=team >/dev/null; $U prefs set gh-account group=team personal-account >/dev/null
check "prefs: the group beats the owner"                    "reset_acct; apush && grep -q 'personal-account (preference group=team)' /tmp/ac"
$U prefs set gh-account project=prp work-account >/dev/null
check "prefs: the project beats the group"                  "reset_acct; apush && grep -q 'work-account on github.com (preference project=prp)' /tmp/ac"
cat > $PRA/.git/hooks/pre-push <<'S'
#!/bin/sh
echo "$GIT_CONFIG_PARAMETERS" > "$HOME/acct/gitcfg"
S
chmod +x $PRA/.git/hooks/pre-push
check "prefs: an https push signs in through gh"            "reset_acct https://github.com/acme/app.git; apush && pushed && grep -q 'gh auth git-credential' $AD/gitcfg && ! grep -q 'SSH key' /tmp/ac"
rm -f $PRA/.git/hooks/pre-push
$U prefs set gh-account project=prp ghost-account >/dev/null
check "negative: account not logged in -> push stops, nothing sent" "reset_acct; ! apush && grep -q 'cannot switch gh to ghost-account' /tmp/ac && grep -q 'nothing was pushed' /tmp/ac && ! pushed"
check "negative: account not logged in -> pr stops, nothing sent"   "reset_acct; ! apr && grep -q 'cannot switch gh to ghost-account' /tmp/ac && ! pushed && ! grep -q 'pr create' $AD/calls"
$U prefs set gh-account project=prp work-account >/dev/null
check "negative: GH_TOKEN would override the account"       "reset_acct; ! env PATH=$AD:\$PATH GH_TOKEN=YOUR_API_KEY $U push prp $AB > /tmp/ac 2>&1 && grep -q 'GH_TOKEN is set' /tmp/ac && ! grep -q YOUR_API_KEY /tmp/ac && ! pushed"
check "negative: a token in the remote URL stops, unprinted" "reset_acct https://x-access-token:YOUR_API_KEY@github.com/acme/app.git; ! apush && grep -q 'carries its own credentials' /tmp/ac && ! grep -q YOUR_API_KEY /tmp/ac && ! pushed"
check "negative: unknown host with a preference stops"      "reset_acct git@github-work:acme/app.git; ! apush && grep -q 'does not know the host' /tmp/ac && ! pushed"
cp $PF /tmp/prefs.ok; echo 'gh-account: work-account' >> $PF
check "negative: an unreadable account line stops the push" "reset_acct; ! apush && grep -q 'cannot understand this line' /tmp/ac && ! pushed"
cp /tmp/prefs.ok $PF
$U prefs set glab-account project=prp work-account >/dev/null; $U prefs set az-account project=prp work-account >/dev/null
check "negative: glab on another account says how to sign in" "reset_acct git@gitlab.acme.invalid:grp/app.git; ! apush && grep -q 'glab auth login --hostname gitlab.acme.invalid' /tmp/ac && ! pushed"
check "negative: az on another account says how to sign in"   "reset_acct git@ssh.dev.azure.com:v3/org/proj/repo; ! apush && grep -q 'Run: az login (as work-account)' /tmp/ac && ! pushed"
$U prefs set az-account project=prp personal-account >/dev/null
check "prefs: az on the right account pushes"               "reset_acct git@ssh.dev.azure.com:v3/org/proj/repo; apush && pushed && grep -q '^account: az account personal-account' /tmp/ac"
owner_of() { python3 -I -c 'import sys;sys.path.insert(0,sys.argv[1]);import prefs;print(prefs.remote_owner(sys.argv[2]))' $P/scripts "$1"; }
check "prefs: owner of each Azure remote URL form"          "for u in git@ssh.dev.azure.com:v3/org/p/r https://dev.azure.com/org/p/_git/r https://org.visualstudio.com/p/_git/r; do test \"\$(owner_of \$u)\" = org || exit 1; done"
check "prefs: orchestrator rules and help name the command" "grep -q 'unigent prefs set' $P/templates/orchestrator.md && $U help | grep -q 'unigent prefs'"
rm -f $PF; $U reg set prp Group=- >/dev/null

unset GIT_SSH_COMMAND GIT_TERMINAL_PROMPT
echo "== $pass passed, $fail failed"
[ "$fail" -eq 0 ]
