#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 60-shared-close
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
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
check "work: a dirty shared worktree blocks dispatch" "! sgo s-dirty > $E2T/sd 2>&1; grep -q 'uncommitted changes' $E2T/sd && grep -q stray $E2T/sd && test ! -f ~/stub/bg-args && test $T0 -eq \$(ls $SH/.git/unigent/tasks | wc -l) && test $L0N -eq \$(grep -c '| shr |' ~/uhome/ledger.md)"
rm $SW/stray
check "work: a waiting session holds the worktree" "$U reg set shr Status=needs-input Session=aaaa9999 >/dev/null; $U dispatch shr L1 ~/uhome/briefs/s.md --dry-run > $E2T/sd; test \$? -eq 2 && grep -q 'may still change the worktree' $E2T/sd"
$U reg set app Status=idle Session=- >/dev/null; printf 'Goal: own branch\nDone when: x\n' > ~/uhome/briefs/own.md
check "work: a project without it still gets a branch per task" "$U dispatch app L1 ~/uhome/briefs/own.md --slug s-own && ! grep -qx work-team-next ~/stub/bg-args && git -C $APP for-each-ref --format='%(refname:short)' refs/heads | grep -q '^worktree-.*-s-own$' && ! grep -q -- '--shared=' ~/stub/bg-args && grep -q 'git branch -m' ~/stub/bg-args"
check "work: push refuses the shared branch" "! $U push shr team/next --dry-run > $E2T/sp 2>&1; grep -q 'shared working branch' $E2T/sp"
gd() { echo "{\"tool_input\":{\"command\":\"$1\"}}" | bash $P/scripts/hooks/guard.sh --shared=team/next; }
check "work: task sessions cannot push it or release" "gd 'git push origin team/next' | grep -q deny && gd 'git push origin HEAD:refs/heads/team/next' | grep -q deny && gd 'unigent release shr' | grep -q deny && ! (gd 'git push -u origin feature/x' | grep -q deny)"
check "release: dry-run changes nothing" "$U release shr --dry-run > $E2T/rel && grep -q ' two' $E2T/rel && test \"\$(git -C $SH log -1 --format=%s main)\" = init"
# cleanup: the branch is merged and the session finished, and the worktree and branch still stay
SHSID=$($U reg get shr 'Task ID')
check "release: fast-forwards the base and pushes nothing" "$U release shr && test \"\$(git -C $SH rev-parse main)\" = \"\$(git -C $SH rev-parse team/next)\" && test -f $SH/two && test -z \"\$(git -C $SH status --porcelain)\" && test \"\$(git -C ~/dev/shr.git log -1 --format=%s main)\" = init && grep -q '| released | team/next -> main |' ~/uhome/ledger.md"
rm -f ~/stub/rm.log; agents "$(sess cccc0909 done "" shr-$SHSID-L1 $SH)"; $U reg set shr Status=idle Session=- >/dev/null; git -C $SH worktree unlock $SW
check "work: a released but unpushed branch keeps the session" "$U cleanup shr > $E2T/sc; test ! -f ~/stub/rm.log && test -d $SW"
git -C $SH push -q origin main   # the owner's own push
check "work: cleanup removes the session, never the worktree or branch" "$U cleanup shr > $E2T/sc; grep -qx cccc0909 ~/stub/rm.log && test -d $SW && git -C $SH show-ref --verify --quiet refs/heads/team/next && ! git -C $SH worktree remove $SW 2>/dev/null"
rm -f ~/stub/agents.json
check "work: cleanup keeps it with no session left" "$U cleanup shr > $E2T/sc; test -d $SW && git -C $SH show-ref --verify --quiet refs/heads/team/next"
(cd $SH && git commit -q --allow-empty -m "owner on main"); (cd $SW && git commit -q --allow-empty -m "task on next")
check "release: refused when the base has moved on" "! $U release shr > $E2T/rel 2>&1; grep -q 'not a fast-forward' $E2T/rel && test \"\$(git -C $SH log -1 --format=%s main)\" = 'owner on main'"
check "release: needs a shared branch" "! $U release app > $E2T/rel 2>&1; grep -q 'no shared working branch' $E2T/rel"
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
check "dev-mode: without Work, runs the local checkout" "$PG/bin/unigent dev-mode on > $E2T/dm && test \"\$(src)\" = $PGR && grep -q 'branch main' $E2T/dm"
check "dev-mode: with Work, runs the shared branch's worktree" "$U reg set plug Work dev && $PG/bin/unigent dev-mode on > $E2T/dm && test \"\$(src)\" = $PGR/.claude/worktrees/work-dev && grep -q 'branch dev' $E2T/dm && grep -q 'reload-plugins' $E2T/dm"
check "dev-mode: status names folder, branch and commit" "(cd $PG/.claude/worktrees/work-dev && git commit -q --allow-empty -m 'seen at once') && $PG/bin/unigent dev-mode status > $E2T/dm && grep -qx 'folder: $PGR/.claude/worktrees/work-dev' $E2T/dm && grep -qx 'branch: dev' $E2T/dm && grep -q '^commit: [0-9a-f]* seen at once' $E2T/dm"
check "dev-mode: off restores the live copy" "$PG/bin/unigent dev-mode off > $E2T/dm && test \"\$(src)\" = thegauravgiri/unigent-plugin && test ! -f ~/.config/unigent/dev && $PG/bin/unigent dev-mode status | grep -q 'dev mode: off' && test \"\$($U reg get plug Work)\" = dev"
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
check "close: list says what may be closed and why not" "$U close closer > $E2T/cl; grep -q '^dddd0001.yes.yes' $E2T/cl && grep -q '^dddd0002.yes.yes' $E2T/cl && grep -q '^dddd0003.no.no.it is working' $E2T/cl && grep -q '^dddd0004.no.no.it is waiting for input' $E2T/cl && ! grep -q dddd0005 $E2T/cl"
check "close: a working session is refused" "! $U close closer dddd0003 2>$E2T/cl && grep -q 'it is working' $E2T/cl && ! grep -q . ~/stub/stop.log"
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
check "close: a stale entry counts as already stopped and is recorded" "$U close closer eeee0001 > $E2T/cl && grep -qx 'already stopped (stale entry): eeee0001' $E2T/cl && grep -q '| $T7 | closer | L1 | - | closed | eeee0001 |' ~/uhome/ledger.md"
sleep 60 & LIVE=$!
fresh; agents "$(sess eeee0002 blocked idle closer-$T8-L1 $C $LIVE)"
check "negative: close: a failed stop of a running session still fails" "! $U close closer eeee0002 > $E2T/cl 2>&1 && grep -q 'claude stop eeee0002 failed' $E2T/cl && ! grep -q '| closed | eeee0002 |' ~/uhome/ledger.md"
kill $LIVE 2>/dev/null
# no pid in the listing, but a process still carries the session id
bash -c 'sleep 60; :' holder eeee0003-0000 & LIVE=$!
fresh; agents "$(sess eeee0003 blocked "" closer-$T8-L1 $C)"
check "negative: close: a process holding the session id counts as running" "! $U close closer eeee0003 && ! grep -q '| closed | eeee0003 |' ~/uhome/ledger.md"
pkill -P $LIVE 2>/dev/null; kill $LIVE 2>/dev/null
rm -f ~/stub/stop.fail
rm -f ~/stub/agents.json
done_part
