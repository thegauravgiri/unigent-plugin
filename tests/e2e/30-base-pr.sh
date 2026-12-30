#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 30-base-pr
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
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
check "onboard (non-interactive) keeps the default and proposes dev" "UNIGENT_NONINTERACTIVE=1 $U onboard based $BA > $E2T/o 2>&1 </dev/null; grep -q 'base-proposal: dev' $E2T/o && test \"\$($U reg get based Base)\" = -"
check "base default: dispatch starts from origin/main" "$U dispatch based L0 ~/uhome/briefs/b.md --dry-run | grep -q 'from origin/main (base main)'"
check "reg set <p> Base <branch> (pair form)"        "$U reg set based Base dev && test \"\$($U reg get based Base)\" = dev"
check "reg set Base rejects a bad name"              "! $U reg set based 'Base=-x y'"
# somebody else pushes to dev after the clone: dispatch must fetch and start from that tip
git clone -q $BR $BC 2>/dev/null; ( cd $BC && git checkout -q dev && echo d2 > d2.txt && git add -A && git commit -qm d2 && git push -q origin dev ); DEVTIP=$(git -C $BC rev-parse HEAD)
wt_on_dev() { # dispatch a task for `based`, then: its worktree exists and sits on origin/dev's new tip
  local id; id=$($U reg get based "Task ID"); local wt=$BA/.claude/worktrees/$id
  test -d "$wt" && test "$(git -C $wt rev-parse HEAD)" = "$DEVTIP"
}
check "dispatch creates the worktree from origin/dev" "$U dispatch based L0 ~/uhome/briefs/b.md > $E2T/dp 2>&1; wt_on_dev && grep -qx -- '--worktree' ~/stub/bg-args && grep -q 'worktree from origin/dev (base branch dev)' ~/stub/bg-args && test -f \$($U home based)/worktree.txt"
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
check "cleanup keeps work not in origin/dev (dry-run says why)" "$U cleanup based --dry-run > $E2T/c; grep -q \"kept worktree $BTASK.*not merged into origin/dev\" $E2T/c && test -d $BWT"
( cd $BA && git merge -q --no-ff -m "into main only" $BTB )
check "merged into main but not dev -> still kept"   "$U cleanup based > $E2T/c; grep -q 'not merged into origin/dev' $E2T/c && test -d $BWT && git -C $BA show-ref --verify --quiet refs/heads/$BTB"
git -C $BA reset -q --hard origin/main
git -C $BA push -q origin $BTB:dev
check "merged into origin/dev -> dry-run reports it" "$U cleanup based --dry-run > $E2T/c; grep -q 'would remove worktree $BTASK and branch $BTB (merged into origin/dev)' $E2T/c && test -d $BWT"
check "merged into origin/dev -> removed"            "$U cleanup based > $E2T/c; grep -q 'merged into origin/dev' $E2T/c && ! test -d $BWT && ! git -C $BA show-ref --verify --quiet refs/heads/$BTB"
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
UNIGENT_NONINTERACTIVE=1 $U onboard solo ~/dev/solo > $E2T/o 2>&1 </dev/null
check "no dev-style branch on the remote -> no proposal" "grep -q 'registered solo' $E2T/o && ! grep -q base-proposal $E2T/o"
check "no remote: base falls back to local with a warning" "$U dispatch solo L0 ~/uhome/briefs/b.md > $E2T/dp 2>&1; grep -q 'has no remote; the task branch starts from local main' $E2T/dp && test -d ~/dev/solo/.claude/worktrees/\$($U reg get solo 'Task ID')"
$U reg set solo Status=idle Session=- "Task ID=-" >/dev/null
check "a missing base branch is refused with the fix"  "$U reg set solo Base nope && ! $U dispatch solo L0 ~/uhome/briefs/b.md --dry-run > $E2T/dp 2>&1; grep -q 'unigent reg set solo Base' $E2T/dp; $U reg set solo Base -"
# real-home guard
GUARD="bash $P/tests/home-guard.sh"
check "guard passes in a throwaway HOME"              "$GUARD"
check "guard fails when HOME is the real home"        "! UNIGENT_TEST_REAL_HOME=\$HOME $GUARD 2>$E2T/g; grep -q 'real home' $E2T/g"
check "guard fails when the unigent home is outside HOME" "! UNIGENT_HOME=/usr $GUARD 2>$E2T/g; grep -q 'outside HOME' $E2T/g"
check "guard allows the real-home override"           "UNIGENT_TEST_ALLOW_HOME=1 UNIGENT_TEST_REAL_HOME=\$HOME $GUARD"
check "e2e.sh refuses to run in the real home"        "! env -i HOME=\$HOME UNIGENT_TEST_REAL_HOME=\$HOME PATH=\$PATH bash $P/tests/e2e.sh > $E2T/g 2>&1; grep -q refusing $E2T/g"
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
check "pr --dry-run: branch, remote, target, title, commits; nothing done" "prurl git@github.acme.invalid:o/r.git; withcli $U pr prp feature/pr-demo --dry-run > $E2T/pr; grep -q 'feature/pr-demo -> origin' $E2T/pr && grep -q 'pull request into dev' $E2T/pr && grep -q '^title: Add the demo feature\$' $E2T/pr && grep -q 'demo change' $E2T/pr && grep -q 'dry run' $E2T/pr && test ! -s $SD/calls && ! git -C $PRB show-ref --verify --quiet refs/heads/feature/pr-demo"
check "pr: GitHub Enterprise -> gh pr create against Base, clean"    "prurl git@github.acme.invalid:o/r.git; withcli $U pr prp > $E2T/pr 2>&1; grep -q 'gh pr create --head feature/pr-demo --base dev --title Add the demo feature --body-file' $SD/calls && grep -q 'pull request #7: https://h.example/o/r/pull/7' $E2T/pr && grep -q 'merges cleanly into dev' $E2T/pr && git -C $PRB show-ref --verify --quiet refs/heads/feature/pr-demo"
check "pr: github.com is recognised as GitHub"                       "python3 -I $P/scripts/pr.py host git@github.com:acme/app.git b dev | grep -q '^kind=github'"
check "pr: the description carries summary, evidence, live-change steps, no added attribution" "grep -q '## Summary' $SD/body.md && grep -q '12 checks passed' $SD/body.md && grep -q 'run the migration' $SD/body.md && ! grep -qi 'generated\|co-authored' $SD/body.md"
check "pr: --title and --body-file are used as given"                "prurl git@github.acme.invalid:o/r.git; echo 'my words' > $SD/my.md; withcli $U pr prp --title 'My title' --body-file $SD/my.md > $E2T/pr 2>&1; grep -q 'title: My title' $E2T/pr && grep -q -- '--title My title --body-file $SD/my.md' $SD/calls"
check "pr: Azure DevOps (ssh remote) -> az repos pr create against Base" "prurl git@ssh.dev.azure.com:v3/org/proj/repo; withcli $U pr prp > $E2T/pr 2>&1; grep -q 'az repos pr create --source-branch feature/pr-demo --target-branch dev --title' $SD/calls && grep -q 'pull request #12: https://dev.azure.com/org/proj/_git/repo/pullrequest/12' $E2T/pr && grep -q 'merges cleanly' $E2T/pr"
check "pr: *.visualstudio.com is recognised as Azure DevOps"          "python3 -I $P/scripts/pr.py host https://acme.visualstudio.com/proj/_git/repo b dev | grep -q 'kind=azure'"
check "pr: GitLab -> glab mr create against Base"                    "prurl git@gitlab.acme.invalid:grp/app.git; withcli $U pr prp > $E2T/pr 2>&1; grep -q 'glab mr create --source-branch feature/pr-demo --target-branch dev --title' $SD/calls && grep -q 'pull request #3: https://h.example/o/r/-/merge_requests/3' $E2T/pr && grep -q 'merges cleanly' $E2T/pr"
check "pr: unknown host -> push only, prints where to open one"      "prurl git@git.acme.invalid:o/r.git; git -C $PRB branch -q -D feature/pr-demo; git -C $PRA update-ref -d refs/remotes/origin/feature/pr-demo; withcli $U pr prp > $E2T/pr 2>&1; grep -q 'unknown git host: pushed only' $E2T/pr && grep -q 'https://git.acme.invalid/o/r' $E2T/pr && test ! -s $SD/calls && git -C $PRB show-ref --verify --quiet refs/heads/feature/pr-demo"
if command -v glab >/dev/null 2>&1; then ok "pr: missing CLI (skipped: glab is installed here)"; else
check "pr: missing CLI -> push only and the web link to the merge request page" "prurl git@gitlab.acme.invalid:grp/app.git; $U pr prp > $E2T/pr 2>&1; grep -q 'glab is not installed: pushed only' $E2T/pr && grep -q 'https://gitlab.acme.invalid/grp/app/-/merge_requests/new?merge_request%5Bsource_branch%5D=feature/pr-demo&merge_request%5Btarget_branch%5D=dev' $E2T/pr"
fi
check "pr: an open PR is reported, not duplicated"                   "prurl git@github.acme.invalid:o/r.git; withcli $U pr prp > /dev/null 2>&1; : > $SD/calls; withcli $U pr prp > $E2T/pr 2>&1; grep -q 'already exists; not opening another' $E2T/pr && grep -q 'pull request #7' $E2T/pr && ! grep -q 'pr create' $SD/calls"
# a conflict: dev changed c.txt too, after the branch was cut
git clone -q $PRB ~/dev/pr-other 2>/dev/null; ( cd ~/dev/pr-other && git checkout -q dev && echo theirs > c.txt && git add -A && git commit -qm "dev edit" && git push -q origin dev )
git -C $PRA fetch -q $PRB dev:refs/remotes/origin/dev
check "pr: a conflict names the conflicting files"                   "prurl git@github.acme.invalid:o/r.git; echo conflict > $SD/state; withcli $U pr prp > $E2T/pr 2>&1; grep -q 'CONFLICTS with dev' $E2T/pr && grep -q '^  c.txt\$' $E2T/pr && ! grep -q '^  n.txt' $E2T/pr && test -z \"\$(git -C $PRA worktree list | grep unigent-pr)\""
for B in main dev develop release/1.0 production; do git -C $PRA branch -q -f $B origin/main 2>/dev/null || true; done
check "pr: refuses shared branches (main, dev)"                      "! withcli $U pr prp main --dry-run && ! withcli $U pr prp dev --dry-run && ! withcli $U pr prp release/1.0 --dry-run"
check "pr: refuses when the remote branch has commits the local lacks (no force)" "git clone -q $PRB ~/dev/pr-other2 2>/dev/null; ( cd ~/dev/pr-other2 && git checkout -q feature/pr-demo && echo r > r.txt && git add -A && git commit -qm remote-only && git push -q origin feature/pr-demo ); git -C $PRA fetch -q $PRB feature/pr-demo:refs/remotes/origin/feature/pr-demo; ! withcli $U pr prp feature/pr-demo > $E2T/pr 2>&1; grep -q 'never force-pushes' $E2T/pr"
OLD2=$HOME/oldplugin2; mkdir -p $OLD2; git -C $P archive b086d89 2>/dev/null | tar -x -C $OLD2 2>/dev/null
check "negative: the release before this feature has no pr command"  "test -d $OLD2/bin && ! bash $OLD2/bin/unigent pr prp --dry-run"
check "pr: nothing is ever pushed to a shared branch"                "! git -C $PRB show-ref --verify --quiet refs/heads/feature/x; test \"\$(git -C $PRB rev-parse main)\" = \"\$(git -C $PRA rev-parse origin/main)\""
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
apush() { acct $U push prp $AB "$@" > $E2T/ac 2>&1; }
apr() { acct $U pr prp $AB "$@" > $E2T/ac 2>&1; }
PF=~/uhome/prefs.md; rm -f $PF
check "prefs: the plugin ships no preferences file"         "test ! -e $P/templates/home/prefs.md && test ! -e $PF && $U prefs | grep -q 'no preferences set'"
check "prefs: none -> push as before, no account call"      "reset_acct; apush && pushed && ! grep -q . $AD/calls && ! grep -q '^account:' $E2T/ac"
check "prefs: none -> pr as before, no account switch"      "reset_acct; apr && pushed && ! grep -qE 'auth|config' $AD/calls && ! grep -q '^account:' $E2T/ac"
check "prefs: set, show, replace, unset"                    "$U prefs set gh-account owner=acme personal-account && $U prefs set gh-account owner=acme work-account && $U prefs | grep -qx 'gh-account owner=acme: work-account' && test \$(grep -c '^gh-account' $PF) = 1 && $U prefs unset gh-account owner=acme && ! grep -q '^gh-account' $PF && ! $U prefs unset gh-account owner=acme"
FAKE=ghp_$(printf 'x%.0s' $(seq 1 36))   # credential-shaped, not a credential
check "prefs: refuses unknown keys, projects and tokens"    "! $U prefs set git-user owner=acme work-account && ! $U prefs set gh-account project=nosuch work-account && ! $U prefs set gh-account owner=acme $FAKE && ! grep -qE '^gh-account|ghp_' $PF"
$U prefs set gh-account owner=ACME work-account >/dev/null
check "prefs: push by remote owner switches gh and says so" "reset_acct; apush && pushed && grep -q 'auth switch --hostname github.com --user work-account' $AD/calls && grep -q '^account: gh account work-account on github.com (preference owner=ACME); switched from personal-account' $E2T/ac && grep -q 'SSH key' $E2T/ac"
check "prefs: already active -> no switch"                  "reset_acct; echo work-account > $AD/gh.active; apush && pushed && ! grep -q 'auth switch' $AD/calls && grep -qx 'account: gh account work-account (preference owner=ACME)' $E2T/ac"
check "prefs: dry run reports the account, changes nothing" "reset_acct; apush --dry-run && grep -q 'would use gh account work-account' $E2T/ac && ! grep -q . $AD/calls && ! pushed && apr --dry-run && grep -q 'would use gh account work-account' $E2T/ac && ! grep -q . $AD/calls"
check "prefs: another owner is left alone"                  "reset_acct git@github.com:other/app.git; apush && pushed && ! grep -q . $AD/calls"
check "prefs: pr switches before it opens the request"      "reset_acct; apr && pushed && grep -q '^account: gh account work-account' $E2T/ac && test \$(grep -n 'auth switch' $AD/calls | cut -d: -f1) -lt \$(grep -n 'pr create' $AD/calls | cut -d: -f1)"
$U reg set prp Group=team >/dev/null; $U prefs set gh-account group=team personal-account >/dev/null
check "prefs: the group beats the owner"                    "reset_acct; apush && grep -q 'personal-account (preference group=team)' $E2T/ac"
$U prefs set gh-account project=prp work-account >/dev/null
check "prefs: the project beats the group"                  "reset_acct; apush && grep -q 'work-account on github.com (preference project=prp)' $E2T/ac"
cat > $PRA/.git/hooks/pre-push <<'S'
#!/bin/sh
echo "$GIT_CONFIG_PARAMETERS" > "$HOME/acct/gitcfg"
S
chmod +x $PRA/.git/hooks/pre-push
check "prefs: an https push signs in through gh"            "reset_acct https://github.com/acme/app.git; apush && pushed && grep -q 'gh auth git-credential' $AD/gitcfg && ! grep -q 'SSH key' $E2T/ac"
rm -f $PRA/.git/hooks/pre-push
$U prefs set gh-account project=prp ghost-account >/dev/null
check "negative: account not logged in -> push stops, nothing sent" "reset_acct; ! apush && grep -q 'cannot switch gh to ghost-account' $E2T/ac && grep -q 'nothing was pushed' $E2T/ac && ! pushed"
check "negative: account not logged in -> pr stops, nothing sent"   "reset_acct; ! apr && grep -q 'cannot switch gh to ghost-account' $E2T/ac && ! pushed && ! grep -q 'pr create' $AD/calls"
$U prefs set gh-account project=prp work-account >/dev/null
check "negative: GH_TOKEN would override the account"       "reset_acct; ! env PATH=$AD:\$PATH GH_TOKEN=YOUR_API_KEY $U push prp $AB > $E2T/ac 2>&1 && grep -q 'GH_TOKEN is set' $E2T/ac && ! grep -q YOUR_API_KEY $E2T/ac && ! pushed"
check "negative: a token in the remote URL stops, unprinted" "reset_acct https://x-access-token:YOUR_API_KEY@github.com/acme/app.git; ! apush && grep -q 'carries its own credentials' $E2T/ac && ! grep -q YOUR_API_KEY $E2T/ac && ! pushed"
check "negative: unknown host with a preference stops"      "reset_acct git@github-work:acme/app.git; ! apush && grep -q 'does not know the host' $E2T/ac && ! pushed"
cp $PF $E2T/prefs.ok; echo 'gh-account: work-account' >> $PF
check "negative: an unreadable account line stops the push" "reset_acct; ! apush && grep -q 'cannot understand this line' $E2T/ac && ! pushed"
cp $E2T/prefs.ok $PF
$U prefs set glab-account project=prp work-account >/dev/null; $U prefs set az-account project=prp work-account >/dev/null
check "negative: glab on another account says how to sign in" "reset_acct git@gitlab.acme.invalid:grp/app.git; ! apush && grep -q 'glab auth login --hostname gitlab.acme.invalid' $E2T/ac && ! pushed"
check "negative: az on another account says how to sign in"   "reset_acct git@ssh.dev.azure.com:v3/org/proj/repo; ! apush && grep -q 'Run: az login (as work-account)' $E2T/ac && ! pushed"
$U prefs set az-account project=prp personal-account >/dev/null
check "prefs: az on the right account pushes"               "reset_acct git@ssh.dev.azure.com:v3/org/proj/repo; apush && pushed && grep -q '^account: az account personal-account' $E2T/ac"
owner_of() { python3 -I -c 'import sys;sys.path.insert(0,sys.argv[1]);import prefs;print(prefs.remote_owner(sys.argv[2]))' $P/scripts "$1"; }
check "prefs: owner of each Azure remote URL form"          "for u in git@ssh.dev.azure.com:v3/org/p/r https://dev.azure.com/org/p/_git/r https://org.visualstudio.com/p/_git/r; do test \"\$(owner_of \$u)\" = org || exit 1; done"
check "prefs: orchestrator rules and help name the command" "grep -q 'unigent prefs set' $P/templates/orchestrator.md && $U help | grep -q 'unigent prefs'"
rm -f $PF; $U reg set prp Group=- >/dev/null
done_part
