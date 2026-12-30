#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 20-helpers
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
git init -q --bare ~/dev/remote.git; git -C $APP remote add origin ~/dev/remote.git; git -C $APP push -q -u origin main
# templates and orchestrator rules
check "brief has live change and time check" "$U template task-brief > $E2T/t; grep -q '^Live change: no | yes' $E2T/t && grep -q '^Time check: ' $E2T/t"
check "handoff has deploy steps"   "$U template handoff > $E2T/t; grep -q '^Deploy (live changes only):' $E2T/t && grep -q 'smoke test' $E2T/t && grep -q 'rollback' $E2T/t"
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
check "Helper: plan refused at L1"   "! go L1 h-plan1 > $E2T/h 2>&1; grep -q 'needs L2' $E2T/h && test ! -f ~/stub/bg-args"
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
check "unreadable helper line refused" "! go L2 h-odd > $E2T/h 2>&1; grep -q 'none, plan, diff or research' $E2T/h"
brief e 'Helper: oracle'
check "unknown helper refused"      "! go L2 h-bad > $E2T/h 2>&1; grep -q 'none, plan, diff or research' $E2T/h"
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
check "bad Fixes line refused"      "! go L1 t-badfix > $E2T/h 2>&1; grep -q 'not a task ID' $E2T/h"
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
check "trial-report keeps"          "$TR | tee $E2T/tr | grep -q '^Decision: KEEP' && grep -q '3 of 6' $E2T/tr && grep -qE 'Time to done.* 40 min .* 35 min' $E2T/tr"
trial no 35 6;  check "trial-report drops" "$TR | grep -q '^Decision: DROP'"
trial yes 10 6; check "trial-report: too slow is the owner's call" "$TR | tee $E2T/tr | grep -q '^Decision: OWNER' && grep -q '30 min longer' $E2T/tr"
trial no 35 5;  check "trial-report: under 6 critiques is the owner's call" "$TR | tee $E2T/tr | grep -q '^Decision: OWNER' && grep -q '5 of the 6' $E2T/tr"
trial yes 35 6; check "trial-report --since filters" "$TR --since 2026-01-14 | tee $E2T/tr | grep -q '^Decision: OWNER' && grep -q '3 of the 6' $E2T/tr"
row 13 09:00 20260113-0900-f L1 dispatched x; row 13 09:00 20260113-0900-f L1 tags fixes=20260111-1000-p
row 25 09:00 20260125-0900-g L1 dispatched x; row 25 09:00 20260125-0900-g L1 tags fixes=20260112-1000-p
check "trial-report counts rework within 7 days only" "$TR | grep -qE '^Rework.* 1 of 6 .* 0 of 4'"
check "trial-report counts owner questions" "$TR | grep -qE '^Owner questions.* 1\.0 .* 0\.0'"
check "trial-report without usage says so" "$TR | grep -q 'Usage trend: not available'"
printf '2026-01-11 10:00,20260111-1000-p,dispatched,10,20\n2026-01-16 10:40,20260116-1000-p,finished,50,45\n' > $TH/usage-log.csv
check "trial-report shows the usage trend" "$TR | grep 'Usage trend' | grep -q 'weekly 20% to 45%'"
echo "$LH" > $TH/ledger.md
check "trial-report on an empty ledger" "$TR | tee $E2T/tr | grep -q 'not enough data' && ! grep -q 'KEEP\|DROP' $E2T/tr"
row 11 10:00 20260111-1000-n L1 dispatched x; row 11 10:30 20260111-1000-n L1 finished done
check "trial-report without trial tasks" "$TR | tee $E2T/tr | grep -q 'not enough data' && ! grep -q 'KEEP\|DROP' $E2T/tr"
check "trial-report rejects a bad date" "! $TR --since soon > $E2T/tr 2>&1; grep -q 'YYYY-MM-DD' $E2T/tr"
check "trial guide exists"          "grep -q 'Trial: control' $P/docs/trial.md"
# bug 1: task branches start from the local default branch, not origin's
echo 99 > ~/uhome/daily-cap; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null; rm -f ~/stub/agents.json
git -C $APP checkout -q main; git -C $APP push -q -u origin main
check "up-to-date repo: dispatch works, no warning" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run > $E2T/b1 2>&1; grep -q 'checks passed' $E2T/b1 && ! grep -q 'ahead of' $E2T/b1"
git -C $APP commit -q --allow-empty -m "local fix one"; git -C $APP commit -q --allow-empty -m "local fix two"
check "dispatch warns when local main is ahead of origin" "$U dispatch app L1 ~/uhome/briefs/x.md --dry-run > $E2T/b1 2>&1; grep -q 'warning: local main is 2 commits ahead of origin/main' $E2T/b1 && grep -q 'checks passed' $E2T/b1"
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
check "needs-input with a Question block is listed" "$U questions > $E2T/q; grep -q 'asks' $E2T/q && grep -q 'Ship it or wait?' $E2T/q && ! grep -q 'Next step' $E2T/q && qhook | grep -q 'NEW from app'"
tq done 'Status: needs input\nSummary: blocked on the staging password\nEvidence: none'
check "needs-input without a Question block shows the summary" "$U questions > $E2T/q; grep -q 'needs input' $E2T/q && grep -q 'blocked on the staging password' $E2T/q"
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
snap 8200000000 0;  check "reset years ahead -> unknown"    "$U usage > $E2T/u; grep -q '^usage: unknown' $E2T/u && ! grep -q '12%' $E2T/u && test \"\$($U usage --mode)\" = unknown"
snap -3600 0;       check "reset in the past -> unknown"     "$U usage | grep -q '^usage: unknown' && ! $U usage | grep -q '12%'"
snap none 0;        check "missing reset time -> unknown"    "$U usage | grep -q '^usage: unknown'"
snap 3600 0 150;    check "percentage over 100 -> unknown"   "$U usage | grep -q '^usage: unknown'"
python3 -c 'import json,os;json.dump({"five_hour":{"used_percentage":12,"resets_at":9e9}},open(os.path.expanduser("~/.config/unigent/usage.json"),"w"))'
check "missing snapshot time -> unknown"                     "$U usage | grep -q '^usage: unknown'"
snap 3600 0;        check "valid snapshot is shown"          "$U usage > $E2T/u; grep -q '5-hour 12% (resets in [01]h' $E2T/u && grep -q -- '-> green' $E2T/u && test \"\$($U usage --mode)\" = green"
snap 3600 25200;    check "stale snapshot is marked"         "$U usage > $E2T/u; grep -qE '^usage: unknown \\(snapshot from [0-9-]+ [0-9:]+, stale\\)' $E2T/u && ! grep -q '12%' $E2T/u"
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
check "pause stops the live session and records paused" "$U pause app > $E2T/p; grep -q 'paused' $E2T/p && grep -qx pppp0001 ~/stub/stop.log && test \"\$($U reg get app Status)\" = paused && $U reg get app Paused | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}\$' && grep -q '| app | L1 | - | paused |' ~/uhome/ledger.md"
agents "$(sess pppp0001 stopped idle app-20260111-0000-p-L1 $APP)"
check "status keeps a stopped paused session paused" "$U status >/dev/null; test \"\$($U reg get app Status)\" = paused"
agents
check "status keeps an unlisted paused session paused" "$U status >/dev/null; test \"\$($U reg get app Status)\" = paused && $U status | grep -q ' paused '"
check "pause again is harmless"                      "$U pause app | grep -q 'already paused'"
$U reg set app Status=idle Session=- >/dev/null
check "pause with no session is refused"             "! $U pause app > $E2T/p 2>&1; grep -q 'no session' $E2T/p"
$U reg set app Status=working Session=pppp0001 >/dev/null; agents "$(sess pppp0001 done idle app-20260111-0000-p-L1 $APP)"
check "pause of a finished session is refused"       "! $U pause app > $E2T/p 2>&1; grep -q 'not running' $E2T/p && test \"\$($U reg get app Status)\" = working"
check "pause of an unknown project is refused"       "! $U pause nope"
$U reg set app Status=paused >/dev/null
# the stub's `claude stop` does nothing, so the paused session still shows as working: it must take no slot
agents "$PS" "$WORK1"
check "paused session does not count toward the cap"  "$U dispatch ws-backend L1 ~/uhome/briefs/h.md --dry-run > $E2T/p 2>&1; grep -q '1 running' $E2T/p && grep -q 'checks passed' $E2T/p"
agents "$PS" "$WORK1" "$WORK2"
check "cap still counts real working sessions"        "$U dispatch ws-backend L1 ~/uhome/briefs/h.md --dry-run > $E2T/p 2>&1; test \$? -eq 2 && grep -q 'concurrency cap: working 2/2' $E2T/p"
agents "$PS"
check "paused session does not make its project busy" "$U dispatch app L1 ~/uhome/briefs/h.md --dry-run | grep -q 'checks passed'"
$U reg set app Status=working >/dev/null
check "negative: the same working session does block" "$U dispatch app L1 ~/uhome/briefs/h.md --dry-run | grep -q 'project busy'"
$U reg set app Status=paused >/dev/null
norm; agents "$(sess pppp0001 stopped idle app-20260111-0000-p-L1 $APP)"
check "cleanup keeps a paused session"               "$U cleanup app > $E2T/c; nolog && grep -q 'kept session pppp0001' $E2T/c"
touch ~/.claude/projects/stub/pppp0001-0000.jsonl
check "resume after a pause works"                   "$U dispatch app L0 ~/uhome/briefs/h.md --resume | grep -q 'dispatched: app' && test \"\$($U reg get app Status)\" = working && test \"\$($U reg get app Paused)\" = -"
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
check "orchestrator rules explain pause and questions" "grep -q 'unigent pause' $P/templates/orchestrator.md && grep -q 'exited before going idle' $P/templates/orchestrator.md && grep -q 'Status: done' $P/templates/orchestrator.md"
check "help lists pause"                             "$U help | grep -q 'unigent pause'"
check "no desktop notification was sent by the suite" "test ! -s $HOME/stub/notify.log"
check "notify.py sends nothing with UNIGENT_NOTIFY=off, and does without it" "python3 -I $P/scripts/notify.py t m && test ! -s $HOME/stub/notify.log && UNIGENT_NOTIFY= python3 -I $P/scripts/notify.py t m; test -s $HOME/stub/notify.log || test \$(uname) = Linux"
done_part
