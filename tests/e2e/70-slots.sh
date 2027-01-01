#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 70-slots
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
# ---- project-slots and max-working: more than one working session per project, and in total ----
MS=$HOME/dev/multi; mkdir -p $MS; (cd $MS && git init -q && echo "# m" > CLAUDE.md && git add -A && git commit -qm init)
python3 -I - "$MS" <<'PY'
import json,os,sys
f=os.path.expanduser("~/.claude.json"); d=json.load(open(f)); d["projects"][sys.argv[1]]={"hasTrustDialogAccepted":True}; json.dump(d,open(f,"w"))
PY
$U onboard multi $MS >/dev/null
echo 999 > ~/uhome/daily-cap; echo green > ~/uhome/usage-mode; rm -f ~/uhome/project-slots ~/uhome/max-working ~/uhome/l3-slots ~/stub/stop.log ~/stub/stop.fail ~/stub/agents-all.json
brief "Multi slots" "" ; cp ~/uhome/briefs/h.md ~/uhome/briefs/m.md
MF=~/uhome/projects/multi/sessions
echo '[]' > ~/stub/agents.json
go2() { echo "$1" > ~/stub/next-id; $U dispatch multi "${2:-L1}" ~/uhome/briefs/m.md ${3:-} > $E2T/m 2>&1; }
dry() { $U dispatch multi "${1:-L1}" ~/uhome/briefs/m.md --dry-run ${2:-} > $E2T/m 2>&1; }
# m <id> <state> <status> <task> [level]: a listed session of multi with a live process
m() { sess "$1" "$2" "$3" "multi-$4-${5:-L1}" "$MS/.claude/worktrees/$4" 4242; }
field() { $U reg sget multi "$1" "$2"; }
check "slots: default: first dispatch starts"    "go2 aaaa1111 && grep -q 'dispatched: multi' $E2T/m"
T1=$($U reg get multi 'Task ID'); agents "$(m aaaa1111 working busy $T1)"
check "negative: slots: default: second dispatch queues as before, naming the limit" "go2 bbbb2222; test \$? -eq 2 && grep -q 'queued: multi L1 (project busy: session aaaa1111 is still running (project slots 1/1))' $E2T/m && test ! -f $MF && test \$($U reg get multi Session) = aaaa1111"
echo 9 > ~/uhome/project-slots
check "negative: slots: a value over 3 means 1"  "dry; test \$? -eq 2 && grep -q 'project slots 1/1' $E2T/m"
echo 2 > ~/uhome/project-slots
check "slots: 2: the second dispatch starts too" "go2 bbbb2222 && grep -q 'dispatched: multi' $E2T/m"
T2=$($U reg get multi 'Task ID')
check "slots: 2: own task and worktree each"     "test $T1 != $T2 && test -d $MS/.claude/worktrees/$T1 && test -d $MS/.claude/worktrees/$T2"
check "slots: 2: both on record, reg get shows the latest" "test \$($U reg get multi Session) = bbbb2222 && $U reg sessions multi | grep -q aaaa1111 && test \$(field $T1 Session) = aaaa1111 && test \$(field aaaa1111 'Task ID') = $T1"
check "slots: each session has its own watchdog" "test -f ~/uhome/.unigent/watchdogs/multi.aaaa1111.pid && test -f ~/uhome/.unigent/watchdogs/multi.bbbb2222.pid"
agents "$(m aaaa1111 working busy $T1)" "$(m bbbb2222 working busy $T2)"
check "slots: 2: a third queues on the total cap" "go2 cccc3333; test \$? -eq 2 && grep -q 'concurrency cap: working 2/2' $E2T/m"
echo 3 > ~/uhome/max-working
check "slots: 2: a third queues on the project's slots" "go2 cccc3333; test \$? -eq 2 && grep -q 'project slots 2/2' $E2T/m && grep -q 'project slots 2/2' ~/uhome/queue.md"
check "max-working: 3 lets another project start beside two" "$U dispatch app L1 ~/uhome/briefs/m.md --dry-run | grep -q 'checks passed (mode green, 2 running)'"
echo 7 > ~/uhome/max-working
check "negative: max-working: a value over 4 means 2" "$U dispatch app L1 ~/uhome/briefs/m.md --dry-run > $E2T/m; test \$? -eq 2 && grep -q 'working 2/2' $E2T/m"
echo 4 > ~/uhome/max-working
# L3 on one project: still within l3-slots
agents "$(m aaaa1111 working busy $T1 L3)"
check "slots: a second L3 on the same project is queued with l3-slots 1" "dry L3 --approved; test \$? -eq 2 && grep -q 'an L3 task is already running' $E2T/m"
echo 2 > ~/uhome/l3-slots
check "slots: and allowed with l3-slots 2"       "dry L3 --approved && grep -q 'checks passed' $E2T/m"
rm -f ~/uhome/l3-slots
# status, hooks and replies act on the right session
agents "$(m aaaa1111 blocked idle $T1)" "$(m bbbb2222 working busy $T2)"
check "slots: status updates each session"       "$U status > $E2T/st; test \$(field aaaa1111 Status) = needs-input && test \$(field bbbb2222 Status) = working && grep -q 'also open on multi: session aaaa1111 · ◆ Claude Code · L1 · needs-input' $E2T/st"
check "slots: reply answers the waiting one, not the latest" "$U reply multi 'yes' > $E2T/m; test \$? -eq 3 && grep -q 'to: multi-$T1-L1' $E2T/m && grep -q 'reply --sent multi aaaa1111' $E2T/m"
check "slots: reply --sent records on that session" "$U reply --sent multi aaaa1111 && test \$(field aaaa1111 Status) = working && test \$(field bbbb2222 Status) = working && grep -q '| $T1 | multi | L1 | - | replied | aaaa1111' ~/uhome/ledger.md"
$U reg sset multi aaaa1111 Status=needs-input >/dev/null; $U reg sset multi bbbb2222 Status=needs-input >/dev/null
check "negative: slots: two waiting and no --session is refused" "! $U reply multi 'yes' > $E2T/m 2>&1 && grep -q 'say which one' $E2T/m && grep -q $T1 $E2T/m && grep -q $T2 $E2T/m"
check "slots: reply --session by task ID"        "$U reply multi 'yes' --session $T1 > $E2T/m; test \$? -eq 3 && grep -q 'to: multi-$T1-L1' $E2T/m"
check "negative: slots: approve needs the task when two wait" "! $U approve multi x > $E2T/m 2>&1 && grep -q 'approve by task ID' $E2T/m"
$U reg sset multi aaaa1111 Status=working >/dev/null; $U reg sset multi bbbb2222 Status=working >/dev/null
check "slots: a finished turn of the older session updates only it" "echo '{\"cwd\":\"$MS\",\"session_id\":\"aaaa1111-0\",\"last_assistant_message\":\"Status: needs input\\nSummary: which\",\"hook_event_name\":\"Stop\"}' | bash $P/scripts/hooks/log-turn.sh; test \$(field aaaa1111 Status) = needs-input && test \$($U reg get multi Status) = working"
$U reg sset multi aaaa1111 Status=working >/dev/null
# pause
agents "$(m aaaa1111 working busy $T1)" "$(m bbbb2222 working busy $T2)"
check "negative: slots: pause without a name is refused when two are live" "! $U pause multi > $E2T/m 2>&1 && grep -q 'say which' $E2T/m && test ! -s ~/stub/stop.log"
check "slots: pause stops only the named session" "$U pause multi $T1 > $E2T/m && test \"\$(cat ~/stub/stop.log)\" = aaaa1111 && test \$(field aaaa1111 Status) = paused && test \$(field bbbb2222 Status) = working && grep -q -- '--session aaaa1111' $E2T/m"
check "slots: a paused session takes no slot"    "dry && grep -q 'checks passed' $E2T/m"
check "negative: slots: --resume with two open sessions needs --session" "! dry L1 --resume && grep -q 'say which to resume' $E2T/m"
mkdir -p ~/.claude/projects/stub; touch ~/.claude/projects/stub/aaaa1111-0000.jsonl
agents "$(sess aaaa1111 stopped idle multi-$T1-L1 $MS/.claude/worktrees/$T1)" "$(m bbbb2222 working busy $T2)"
check "slots: --resume --session continues that one" "UNIGENT_RESUME_RESTART=1 go2 aaaa9999 L1 '--resume --session aaaa1111' && grep -q 'task $T1' $E2T/m || { cat $E2T/m; false; } && test \$(field $T1 Session) = aaaa9999 && test \$($U reg get multi Session) = bbbb2222"
# close: the finished one only
mkdir -p $MS/.claude/worktrees/$T1/.agent/tasks/$T1; printf 'Status: done\nSummary: one\n' > $MS/.claude/worktrees/$T1/.agent/tasks/$T1/result.md
$U reg sset multi aaaa9999 Status=idle >/dev/null; rm -f ~/stub/stop.log
agents "$(m aaaa9999 done idle $T1)" "$(m bbbb2222 working busy $T2)"
check "slots: close --list judges each session"  "$U close multi --list > $E2T/m; grep -q \"^aaaa9999.yes.yes\" $E2T/m && grep -q \"^bbbb2222.no.no.it is working\" $E2T/m"
check "negative: slots: the working one is not closed" "! $U close multi bbbb2222 > $E2T/m 2>&1 && test ! -s ~/stub/stop.log"
check "slots: cleanup keeps a working session"   "$U cleanup multi --dry-run > $E2T/m; ! grep -q 'would remove session bbbb2222' $E2T/m"
check "slots: close --finished closes only the finished one" "$U close multi --finished > $E2T/m && test \"\$(cat ~/stub/stop.log)\" = aaaa9999"
# reuse: the finished older session is stopped, the working one stays on record
rm -f ~/stub/stop.log
check "slots: a new task reuses the finished session and keeps the working one" "go2 dddd4444 && test \"\$(cat ~/stub/stop.log)\" = aaaa9999 && $U reg sessions multi | grep -q bbbb2222 && ! $U reg sessions multi | grep -q aaaa9999 && grep -q 'reused | stopped aaaa9999' ~/uhome/ledger.md"
T3=$($U reg get multi 'Task ID')
$U reg sset multi bbbb2222 Status=idle >/dev/null; agents "$(m dddd4444 working busy $T3)"
check "slots: status forgets a finished session that is gone" "$U status >/dev/null && ! $U reg sessions multi | grep -q bbbb2222"
# a shared working branch has one worktree: always 1
$U reg set multi Work dev Status=idle Session=- >/dev/null; rm -f $MF; agents "$(m dddd4444 working busy $T3)"
$U reg set multi Session=dddd4444 Status=working >/dev/null
check "negative: slots: a shared working branch stays at 1" "dry; test \$? -eq 2 && grep -q 'project-slots is 2 but does not apply to multi (shared working branch' $E2T/m && grep -q 'project slots 1/1' $E2T/m"
check "slots: status says the setting is ignored" "$U status | grep -q 'does not apply to multi (shared working branch)'"
check "slots: docs and orchestrator rules name both settings" "grep -q 'project-slots' $P/templates/orchestrator.md && grep -q 'max-working' $P/templates/orchestrator.md && grep -q 'project-slots' $P/README.md && grep -q 'max-working' $P/docs/spec.md"
$U reg set multi Work - Status=idle Session=- >/dev/null; rm -f ~/uhome/project-slots ~/uhome/max-working ~/uhome/daily-cap ~/stub/next-id ~/stub/stop.log ~/stub/agents.json $MF
done_part
