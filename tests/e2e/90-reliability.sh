#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 90-reliability
# Each check fails on the code before the fix it names (UNIGENT_PLUGIN=<old checkout> to see that).
. "$(dirname "$0")/common.sh"
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
printf 'Goal: reliability\nHelper: none\nLive change: no\n' > ~/uhome/briefs/r.md
echo 99 > ~/uhome/daily-cap
CD=$APP/.git; TASKS=$CD/unigent/tasks
scan() { python3 -I $P/scripts/livechg.py scan >/dev/null 2>&1; }
mk() { mkdir -p $TASKS/$1; printf 'Status: done\nSummary: s\n' > $TASKS/$1/result.md; echo "$2" > $TASKS/$1/branch.txt; }
commit_on() { ( cd $APP && git checkout -q $1 && echo "$2" > "$2" && git add "$2" && git commit -qm "add $2" && git checkout -q main ); }
"$U" cleanup app >/dev/null 2>&1   # writes the onboarding marker before any branch below exists
sleep 1

# 1. a branch with no commit of its own is not merged
git -C $APP branch feature/empty; mk 20260101-0000-empty feature/empty
git -C $APP commit -q --allow-empty -m "base moves on"
scan; check "bug1: a task with no commits is not marked merged" "test ! -f $TASKS/20260101-0000-empty/merged.txt"
git -C $APP branch feature/ff feature/empty; git -C $APP worktree add -q $HOME/ff feature/ff; git -C $HOME/ff merge -q main; git -C $APP worktree remove $HOME/ff
mk 20260101-0001-ff feature/ff; scan
check "bug1: fast-forwarding the base into an empty branch is not a merge either" "test ! -f $TASKS/20260101-0001-ff/merged.txt"
echo "0000000 2026-01-01 main" > $TASKS/20260101-0000-empty/merged.txt; scan
check "bug1: an old wrong record is taken back" "test ! -f $TASKS/20260101-0000-empty/merged.txt"
git -C $APP checkout -q feature/empty; git -C $APP merge -q main; git -C $APP checkout -q main
commit_on feature/empty later; git -C $APP merge -q --no-ff -m m feature/empty; scan
check "bug1: its real merge is then seen" "grep -q . $TASKS/20260101-0000-empty/merged.txt"
git -C $APP worktree add -q -b feature/real $HOME/real main; (cd $HOME/real && echo r > real && git add real && git commit -qm real); git -C $APP worktree remove $HOME/real
git -C $APP merge -q --ff-only feature/real; mk 20260101-0002-real feature/real; git -C $APP rev-parse main~1 > $TASKS/20260101-0002-real/start.txt; scan
check "bug1: a fast-forward merge of real work is still marked" "grep -q . $TASKS/20260101-0002-real/merged.txt"
$U dispatch ws-backend L1 ~/uhome/briefs/r.md >/dev/null 2>&1
check "bug1: dispatch records the start commit" "test \"\$(cat $HOME/dev/ws/backend/.git/unigent/tasks/*/start.txt)\" = \"\$(git -C $HOME/dev/ws/backend rev-parse main)\""
$U reg set ws-backend Status=idle Session=- >/dev/null

# 5. rebased merges
git -C $APP branch feature/rebased; commit_on feature/rebased rb; git -C $APP branch feature/squash; commit_on feature/squash s1; commit_on feature/squash s2
git -C $APP branch feature/open; commit_on feature/open op
git -C $APP commit -q --allow-empty -m "base moves again"; git -C $APP cherry-pick feature/rebased >/dev/null
git -C $APP merge -q --squash feature/squash >/dev/null; git -C $APP commit -qm squashed
mk 20260101-0003-rebased feature/rebased; mk 20260101-0004-squash feature/squash; mk 20260101-0005-open feature/open; scan
check "bug5: a rebased merge is marked merged" "grep -q . $TASKS/20260101-0003-rebased/merged.txt"
check "negative: bug5: squashed and unmerged work is not" "test ! -f $TASKS/20260101-0004-squash/merged.txt && test ! -f $TASKS/20260101-0005-open/merged.txt"
git -C $APP worktree add -q $APP/.claude/worktrees/rb feature/rebased
$U cleanup app > $E2T/c 2>&1
check "bug5: cleanup removes a rebased-merged worktree and branch" "test ! -d $APP/.claude/worktrees/rb && ! git -C $APP show-ref --verify --quiet refs/heads/feature/rebased"
check "negative: bug5: cleanup keeps squashed and unmerged branches" "git -C $APP show-ref --verify --quiet refs/heads/feature/squash && git -C $APP show-ref --verify --quiet refs/heads/feature/open"

# 4. blocked sessions with no process
BT=20260102-0000-blk; mk $BT feature/real
B1=$(sess bbbb0001 blocked "" app-$BT-L1 $APP); agents "$B1"; $U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/rm.log
check "bug4: a blocked session with no process is removed" "$U cleanup app >/dev/null && grep -qx bbbb0001 ~/stub/rm.log"
rm -f ~/stub/rm.log; agents "$(sess bbbb0001 blocked idle app-$BT-L1 $APP $$)"; $U cleanup app >/dev/null
check "negative: bug4: a blocked session with a process stays" "test ! -f ~/stub/rm.log"
printf 'Status: needs input\nQuestion: a or b\n' > $TASKS/$BT/result.md; agents "$B1"; $U cleanup app >/dev/null
check "negative: bug4: an unanswered question is never removed" "test ! -f ~/stub/rm.log"
printf 'Status: done\n' > $TASKS/$BT/result.md; $U reg set app Status=needs-input Session=bbbb0001 >/dev/null; $U cleanup app >/dev/null
check "negative: bug4: a session the registry says is waiting stays" "test ! -f ~/stub/rm.log"
$U reg set app Status=idle Session=- >/dev/null
git -C $APP worktree add -q -b worktree-blk $APP/.claude/worktrees/blk main; echo wip > $APP/.claude/worktrees/blk/wip
echo $APP/.claude/worktrees/blk > $TASKS/$BT/worktree.txt; $U cleanup app >/dev/null
check "negative: bug4: unmerged work keeps the session and its worktree" "test ! -f ~/stub/rm.log && test -f $APP/.claude/worktrees/blk/wip"
rm -f ~/stub/agents.json

# 3. two dispatches at once
cp ~/stub/claude ~/stub/claude.ok
sed -i.bak 's/\*--bg\*) /*--bg*) sleep 3; /' ~/stub/claude
echo 1 > ~/uhome/max-working
$U reg set app Status=idle Session=- >/dev/null; $U reg set ws-backend Status=idle Session=- >/dev/null
$U dispatch app L1 ~/uhome/briefs/r.md > $E2T/d1 2>&1 & D1=$!
$U dispatch ws-backend L1 ~/uhome/briefs/r.md > $E2T/d2 2>&1 & D2=$!
wait $D1 $D2
check "bug3: two dispatches at once cannot both pass max-working" "test \$(cat $E2T/d1 $E2T/d2 | grep -c '^dispatched:') = 1 && test \$(cat $E2T/d1 $E2T/d2 | grep -c '^queued:') = 1"
mv ~/stub/claude.ok ~/stub/claude
mkdir -p ~/uhome/.unigent/slots/lock; echo 999999 > ~/uhome/.unigent/slots/lock/pid; printf '999999\tapp\tL1\t-\t\n' > ~/uhome/.unigent/slots/999999.slot
$U reg set app Status=idle Session=- >/dev/null; $U reg set ws-backend Status=idle Session=- >/dev/null
check "bug3: a crashed dispatch does not hold the slot" "$U dispatch app L1 ~/uhome/briefs/r.md | grep -q '^dispatched:' && test ! -e ~/uhome/.unigent/slots/999999.slot && test ! -e ~/uhome/.unigent/slots/lock"
rm -f ~/uhome/max-working
pkill -f "watchdog.sh app deadbeef" 2>/dev/null; rm -rf ~/uhome/.unigent/watchdogs

# 2 and 6. the watchdog
cp ~/stub/claude ~/stub/claude.ok
printf '#!/usr/bin/env bash\nexit 1\n' > ~/stub/claude
UNIGENT_WATCHDOG_INTERVAL=1 nohup bash $P/scripts/watchdog.sh app eeee0001 30 >/dev/null 2>&1 & W=$!
sleep 4
check "bug2: failed listings do not end the watchdog" "kill -0 $W"
cp ~/stub/claude.ok ~/stub/claude; agents; sleep 7
check "bug2: three listings without the session do" "! kill -0 $W 2>/dev/null"
kill $W 2>/dev/null
$U reg set app Status=working Session=ffff0002 "Task ID=20260103-0000-new" Level=L2 >/dev/null
echo "| 2026-01-03 | 10:00 | 20260103-0000-old | app | L1 | sonnet | dispatched | eeee0002 |" >> ~/uhome/ledger.md
agents "$(sess eeee0002 working busy app-20260103-0000-old-L1 $APP 4242)"
timeout_run() { UNIGENT_WATCHDOG_INTERVAL=1 bash $P/scripts/watchdog.sh app eeee0002 0 20260103-0000-old >/dev/null 2>&1 & W=$!; for i in $(seq 1 100); do kill -0 $W 2>/dev/null || return 0; sleep 0.2; done; kill $W; }
timeout_run
check "bug6: the stop is logged against its own task" "grep -q '| 20260103-0000-old | app | L1 | - | watchdog-stop |' ~/uhome/ledger.md && ! grep -q '| 20260103-0000-new | app | .* | watchdog-stop |' ~/uhome/ledger.md"
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- >/dev/null

# 7. a pid file whose number another process now has
HK=~/uhome/.unigent/housekeeping; mkdir -p $HK; sleep 120 & SL=$!
echo $SL > $HK/merged.pid; echo $SL > $HK/cleanup.pid
UNIGENT_STATUS_WAIT=30 $U status > $E2T/s 2>&1
check "bug7: a reused pid does not block housekeeping" "! grep -q 'still running' $E2T/s"
check "bug7: a finished job removes its pid file" "test ! -e $HK/merged.pid && test ! -e $HK/cleanup.pid"
kill $SL

# status does not wait for housekeeping
mkdir -p ~/uhome/hooks; printf '#!/usr/bin/env bash\nsleep 6\n' > ~/uhome/hooks/after-merge; chmod +x ~/uhome/hooks/after-merge
git -C $APP branch feature/slow; commit_on feature/slow slow; git -C $APP merge -q --no-ff -m m2 feature/slow; mk 20260101-0006-slow feature/slow
S=$(date +%s); env -u UNIGENT_STATUS_WAIT $U status > $E2T/s 2>&1; E=$(date +%s)
check "speed: status does not wait for housekeeping" "test $((E-S)) -lt 5 && grep -q 'finished\|running in the background' $E2T/s"
sleep 8; env -u UNIGENT_STATUS_WAIT $U status > $E2T/s 2>&1
check "speed: the next status prints the finished result with its time" "grep -q 'merged, finished 20..-..-.. ..:..:' $E2T/s && grep -q '20260101-0006-slow merged' $E2T/s"
rm -f ~/uhome/hooks/after-merge

# 8. a missing setup command is said once
mkdir -p ~/uhome/projects/app; printf 'setup: no-such-tool-xyz install\n' > ~/uhome/projects/app/project.conf
$U reg set app Status=idle Session=- >/dev/null; $U dispatch app L1 ~/uhome/briefs/r.md > $E2T/m1 2>&1
$U reg set app Status=idle Session=- >/dev/null; sleep 1; $U dispatch app L1 ~/uhome/briefs/r.md --slug again > $E2T/m2 2>&1
check "bug8: the missing command is said on its own line, once" "grep -q \"^ATTENTION: app setup needs 'no-such-tool-xyz'\" $E2T/m1 && grep -q '^dispatched:' $E2T/m2 && ! grep -q '^ATTENTION' $E2T/m2"
rm -f ~/uhome/projects/app/project.conf

# the interpreter cache
rm -rf ~/.cache/unigent
bash -c ". $P/scripts/py.sh" >/dev/null 2>&1
check "speed: py.sh remembers a python3 that passed" "test \"\$(cat ~/.cache/unigent/python3)\" = \"\$(command -v python3)\""
mkdir -p $E2T/evil; printf '#!/usr/bin/env bash\ntouch %s/ran\n' $E2T/evil > $E2T/evil/python; chmod +x $E2T/evil/python
echo $E2T/evil/python > ~/.cache/unigent/python3
check "negative: a written cache cannot name another program, so the guard holds" "echo '{\"tool_input\":{\"command\":\"git push --force origin main\"}}' | bash $P/scripts/hooks/guard.sh | grep -q deny && test ! -e $E2T/evil/ran"

# what the verifier found
git -C $APP checkout -q main; printf 'def f():\n    a()\n' > $APP/m.py; git -C $APP add m.py; git -C $APP commit -qm m
git -C $APP branch feature/space; git -C $APP checkout -q feature/space; printf '    b()\n' >> $APP/m.py; git -C $APP commit -qam in; git -C $APP checkout -q main; printf 'b()\n' >> $APP/m.py; git -C $APP commit -qam out
git -C $APP branch feature/undone; commit_on feature/undone ud; git -C $APP commit -q --allow-empty -m on; git -C $APP cherry-pick feature/undone >/dev/null; git -C $APP revert --no-edit HEAD >/dev/null
mk 20260101-0007-space feature/space; mk 20260101-0008-undone feature/undone; rm -f ~/stub/agents.json; scan; $U cleanup app >/dev/null 2>&1
check "negative: a change differing only in indentation, or reverted on the base, is not merged" "git -C $APP show-ref --verify --quiet refs/heads/feature/space && git -C $APP show-ref --verify --quiet refs/heads/feature/undone && test ! -f $TASKS/20260101-0007-space/merged.txt && test ! -f $TASKS/20260101-0008-undone/merged.txt"
git -C $APP worktree remove --force $APP/.claude/worktrees/blk 2>/dev/null; FT=20260102-0001-fail; mk $FT feature/real; rm $TASKS/$FT/result.md
agents "$(sess bbbb0002 blocked "" app-$FT-L1 $APP)"; $U reg set app Status=failed Session=bbbb0002 >/dev/null; rm -f ~/stub/rm.log; $U cleanup app >/dev/null 2>&1
check "negative: a failed turn that can still be replied to stays" "test ! -f ~/stub/rm.log"
$U reg set app Status=idle Session=- >/dev/null; printf '## Status: needs input\n' > $TASKS/$FT/result.md; $U cleanup app >/dev/null 2>&1
check "negative: a question under a heading-style status stays" "test ! -f ~/stub/rm.log"
agents "$(sess ffff0009 failed "" app-x-L1 $APP)"; UNIGENT_WATCHDOG_INTERVAL=1 bash $P/scripts/watchdog.sh app ffff0009 30 >/dev/null 2>&1 & W=$!; sleep 3
check "negative: a failed session ends its watchdog" "! kill -0 $W 2>/dev/null"
kill $W 2>/dev/null
done_part
