#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 10-core
BEFORE_STUBS=$(dirname "$0")/typecheck.sh
. "$(dirname "$0")/common.sh"

check "py.sh finds python"        'bash -c ". $P/scripts/py.sh; pyx -c \"print(1)\""'
check "unigent help"               "$U help | grep -q dispatch"
check "unigent version"            "test -n \"\$($U version)\" && $U version | grep -qF \"\$(sed -n 's/.*\"version\": *\"\([^\"]*\)\".*/\1/p' $P/.claude-plugin/plugin.json)\""
check "setup creates home"         "$U setup ~/uhome --roots ~/dev && test -f ~/uhome/registry.md && test -f ~/uhome/.unigent/orchestrator.md && test -x ~/uhome/start"
check "home CLAUDE.md imports"     "grep -q '@.unigent/orchestrator.md' ~/uhome/CLAUDE.md"
check "no symlinks in home"        "! find ~/uhome -maxdepth 1 -type l | grep -q ."
check "discover lists 4"           "$U discover | tee $E2T/d && grep -q ws-backend $E2T/d && grep -q ws-frontend $E2T/d && grep -q ' app' $E2T/d && ! grep -qE ' ws +' $E2T/d"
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
check "L3 needs approval"          "! $U dispatch app L3 ~/uhome/briefs/x.md --dry-run 2>&1 | tee $E2T/l3; grep -q approval $E2T/l3"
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
check "resume live -> exit 3"      "$U reg set app Status=idle Session=deadbeef 'Task ID=20260101-0000-t' Level=L0 >/dev/null; $U dispatch app L0 ~/uhome/briefs/x.md --resume > $E2T/live; rc=\$?; cat $E2T/live; test \$rc -eq 3 && grep -q 'to: app-T-L0' $E2T/live && grep -q 'dispatch --sent app L0' $E2T/live && ! grep -q 'dispatched:' $E2T/live"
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
check "reply live: no --context unchanged" "$U reply app \"\$OWN\" > $E2T/rl0; test \$? -eq 3; grep -qxF '  message: Reply from the owner (relayed by the orchestrator): $OWN' $E2T/rl0 && ! grep -q 'Context checked' $E2T/rl0"
check "reply live: --context two parts" "$U reply app \"\$OWN\" --context 'X is done: checked with git log' > $E2T/rl1; test \$? -eq 3; grep -qxF '  message: Reply from the owner (relayed by the orchestrator): $OWN' $E2T/rl1 && grep -qF \"Context checked by the orchestrator (facts, not the owner's decision): X is done: checked with git log\" $E2T/rl1"
check "reply: context with 'approve' stays out of owner part" "$U reply app \"\$OWN\" --context 'I approve option B' > $E2T/rl2; grep -F 'Reply from the owner' $E2T/rl2 | grep -qxF '  message: Reply from the owner (relayed by the orchestrator): $OWN' && ! grep -F 'Reply from the owner' $E2T/rl2 | grep -qi approve && grep -qF 'I approve option B' $E2T/rl2"
check "reply: --context-file" "printf 'file fact\n' > $E2T/ctxf; $U reply app 'ok' --context-file $E2T/ctxf | grep -q 'facts, not the owner.s decision): file fact'"
check "reply: context recorded apart" "grep -q 'Owner (verbatim)' \"\$($U home app)/replies.md\" && grep -q 'Orchestrator context' \"\$($U home app)/replies.md\""
echo '[{"kind":"background","id":"deadbeef","sessionId":"deadbeef-0000","status":"idle","state":"done","name":"app-T-L0"}]' > ~/stub/agents.json
check "reply resume: no --context = old message" "$U reply app 'plain answer' | grep -q answered && sed -n 1,200p ~/stub/bg-args | grep -q 'Reply from the owner' && ! grep -q 'Context checked' ~/stub/bg-args"
check "reply resume: --context part" "$U reply app 'plain answer' --context 'fact one' | grep -q answered && grep -qF \"Context checked by the orchestrator (facts, not the owner's decision): fact one\" ~/stub/bg-args"
check "reply: --context missing value fails" "! $U reply app x --context 2>/dev/null"
rm -f ~/stub/agents.json
# Checks: light | full (brief line; default full keeps today's prompt)
check "checks: template placeholder dry-run = full" "grep -q '^Checks:' $P/templates/task-brief.md && $U dispatch app L1 ~/uhome/briefs/x.md --dry-run > $E2T/ck0; grep -q 'checks passed' $E2T/ck0 && ! grep -q '^checks:' $E2T/ck0"
sed 's/^Checks:.*/Checks: light, because a two-line copy edit/' ~/uhome/briefs/x.md > ~/uhome/briefs/light.md
sed 's/^Checks:.*/Checks: sometimes/' ~/uhome/briefs/x.md > ~/uhome/briefs/badchk.md
sed '/^Checks:/d' ~/uhome/briefs/x.md > ~/uhome/briefs/nochk.md
check "checks: light shown in dry-run" "$U dispatch app L1 ~/uhome/briefs/light.md --dry-run | grep -q '^checks: light'"
check "checks: bad value refused" "! $U dispatch app L1 ~/uhome/briefs/badchk.md --dry-run 2>&1 | grep -q 'checks passed' && $U dispatch app L1 ~/uhome/briefs/badchk.md --dry-run 2>&1 | grep -q 'use light or full'"
check "checks: no line = full (dry-run)" "$U dispatch app L1 ~/uhome/briefs/nochk.md --dry-run | grep -q 'checks passed'"
cp ~/uhome/ledger.md $E2T/ledger.ck; cp ~/uhome/registry.md $E2T/registry.ck
for b in x nochk light; do
  $U reg set app Status=idle Session=- >/dev/null
  rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/$b.md >/dev/null 2>&1
  cp ~/stub/bg-args $E2T/prompt-$b 2>/dev/null || : > $E2T/prompt-$b
done
check "checks: default prompt has no light rule" "grep -q 'Level rules' $E2T/prompt-x && grep -q 'Level rules' $E2T/prompt-nochk && ! grep -qi 'checks: light' $E2T/prompt-x $E2T/prompt-nochk && ! grep -q 'Lighthouse' $E2T/prompt-x"
check "checks: light prompt carries the rule" "grep -q 'Checks: light. The brief marks this a small change' $E2T/prompt-light && grep -q 'Lighthouse' $E2T/prompt-light"
check "checks: light tagged in ledger" "grep -q 'checks=light' ~/uhome/ledger.md"
cp $E2T/ledger.ck ~/uhome/ledger.md; cp $E2T/registry.ck ~/uhome/registry.md   # the real dispatches above must not count toward later caps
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
check "newer watchdog keeps going" "kill -0 $W2 && grep -qx $W2 ~/uhome/.unigent/watchdogs/app.cafe0001.pid"
kill $W2 2>/dev/null; rm -f ~/stub/agents.json
# daily cap: 6 by default, owner-set in daily-cap; garbage falls back to 6
cp ~/uhome/ledger.md $E2T/ledger.bak
for i in 1 2 3 4 5 6; do echo "| $(date +%Y-%m-%d) | 00:0$i | T$i | app | L1 | sonnet | dispatched | x |" >> ~/uhome/ledger.md; done
check "daily cap queues at 6"      "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run | grep -q 'daily cap: 6 of 6'; test \${PIPESTATUS[0]} -eq 2"
echo 8 > ~/uhome/daily-cap
check "daily-cap 8 allows a 7th"   "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run"
echo lots > ~/uhome/daily-cap
check "bad daily-cap falls back"   "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run; test \$? -eq 2"
rm -f ~/uhome/daily-cap; cp $E2T/ledger.bak ~/uhome/ledger.md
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
check "two working still queue a third" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run > $E2T/q; test \$? -eq 2 && grep -q 'concurrency cap: working 2/2' $E2T/q"
agents "$BIG"
check "second L3 queued"           "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > $E2T/q; test \$? -eq 2 && grep -q 'an L3 task is already running' $E2T/q"
agents "$WORK1"
check "L3 allowed beside L1"       "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run | grep -q 'checks passed'"
# l3-slots: default 1 keeps today's rule; 2 lets a second L3 run on another project; the total cap still holds
BIG2=$(sess aaaa0006 working busy more-20260101-0000-f-L3 /x/f 17)
rm -f ~/uhome/l3-slots; agents "$BIG"
check "l3-slots: default 1 -> second L3 queued as before" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > $E2T/q; test \$? -eq 2 && grep -q 'an L3 task is already running' $E2T/q"
echo 2 > ~/uhome/l3-slots
check "l3-slots: 2 -> second L3 on another project allowed" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run | grep -q 'checks passed'"
agents "$BIG" "$BIG2"
check "l3-slots: 2 -> a third L3 is queued" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > $E2T/q; test \$? -eq 2 && grep -q 'concurrency cap\|L3 tasks are already running' $E2T/q"
agents "$BIG" "$WORK1"
check "l3-slots: the total working cap still applies" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > $E2T/q; test \$? -eq 2 && grep -q 'concurrency cap' $E2T/q"
echo 7 > ~/uhome/l3-slots; agents "$BIG"
check "l3-slots: a bad value means 1" "$U dispatch app L3 ~/uhome/briefs/x.md --approved --dry-run > $E2T/q; test \$? -eq 2"
rm -f ~/uhome/l3-slots
# cleanup decides for itself whether work is merged: \`claude rm\` deletes a worktree once its commits are pushed
CT=20260102-0000-push; CW=$APP/.claude/worktrees/push; DONE=$(sess cccc0001 done "" app-$CT-L1 $APP); STOP=$(sess cccc0001 stopped "" app-$CT-L1 $APP)
git -C $APP worktree add -q -b feature/push-me $CW && (cd $CW && echo p > p && git add p && git commit -qm p)
mkdir -p $CD/unigent/tasks/$CT; echo "$CW" > $CD/unigent/tasks/$CT/worktree.txt
git init -q --bare ~/dev/remote.git; git -C $APP remote add origin ~/dev/remote.git; git -C $APP push -q -u origin feature/push-me
norm() { rm -f ~/stub/rm.log; }; nolog() { test ! -f ~/stub/rm.log; }
norm; agents "$DONE"; check "cleanup keeps pushed unmerged (done)" "$U cleanup app > $E2T/c; nolog && grep -q 'kept session cccc0001' $E2T/c && test -d $CW"
norm; agents "$STOP"; check "cleanup keeps pushed unmerged (stopped)" "$U cleanup app > $E2T/c; nolog && grep -q 'kept session cccc0001' $E2T/c"
norm; rm $CD/unigent/tasks/$CT/worktree.txt; check "cleanup keeps unknown worktree" "$U cleanup app > $E2T/c; nolog && grep -q 'kept session cccc0001' $E2T/c"
echo "$CW" > $CD/unigent/tasks/$CT/worktree.txt; git -C $APP merge -q --no-edit feature/push-me
norm; echo stray > $CW/stray; check "cleanup keeps untracked files" "$U cleanup app > $E2T/c; nolog && grep -q 'kept session cccc0001' $E2T/c"; rm $CW/stray
norm; agents "$DONE"; $U reg set app Status=needs-input Session=cccc0001 >/dev/null
check "cleanup keeps waiting session" "$U cleanup app > $E2T/c; nolog && grep -q 'kept session cccc0001' $E2T/c"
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
done_part
