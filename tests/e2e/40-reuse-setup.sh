#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 40-reuse-setup
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
# ---- attach files and session reuse ----
echo 99 > ~/uhome/daily-cap; rm -f ~/stub/agents.json ~/stub/agents-all.json ~/stub/stop.log; $U reg set app Status=idle Session=- "Task ID=-" >/dev/null
printf 'Goal: attach test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/at.md
mkdir -p ~/shots; printf 'png-bytes' > ~/shots/Screen\ Shot.png; printf 'log line\n' > ~/shots/err.log; mkdir -p ~/shots2; printf 'other' > ~/shots2/err.log
atask() { $U reg get app "Task ID"; }
check "attach: copies files into context/, safe names, repeatable" "$U dispatch app L1 ~/uhome/briefs/at.md --slug att --attach ~/shots/Screen\ Shot.png --attach ~/shots/err.log --attach ~/shots2/err.log > $E2T/at 2>&1; T=\$($U home app); test -s \"\$T/context/Screen_Shot.png\" && test -s \"\$T/context/err.log\" && test \"\$(cat \$T/context/2-err.log)\" = other"
check "attach: the brief the session reads lists the files" "T=\$($U home app); grep -q 'Attached files' \$T/brief.md && grep -q -- '- Screen_Shot.png' \$T/brief.md && grep -q -- '- 2-err.log' \$T/brief.md"
check "attach: the session prompt names them" "grep -q 'Attached files, copied to .*Screen_Shot.png, err.log, 2-err.log' ~/stub/bg-args"
check "attach: the original is left in place"  "test -f ~/shots/err.log"
$U reg set app Status=idle Session=- "Task ID=-" >/dev/null; rm -f ~/stub/bg-args
check "attach: a missing file is refused, nothing launched" "! $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots/nope.png > $E2T/at 2>&1; grep -q 'attachment not found' $E2T/at && test ! -f ~/stub/bg-args"
check "attach: a directory is refused"                      "! $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots > $E2T/at 2>&1; grep -q 'not a file' $E2T/at"
dd if=/dev/zero of=~/shots/big.bin bs=1048576 count=2 2>/dev/null
check "attach: over the size limit is refused with the limit" "! UNIGENT_ATTACH_MAX_MB=1 $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots/big.bin > $E2T/at 2>&1; grep -q 'too large' $E2T/at && grep -q 'limit is 1 MB' $E2T/at && test ! -f ~/stub/bg-args"
check "attach: under the limit is accepted (dry-run lists it)" "UNIGENT_ATTACH_MAX_MB=3 $U dispatch app L1 ~/uhome/briefs/at.md --attach ~/shots/big.bin --dry-run | grep -q 'attachments: big.bin'"
check "attach: --attach without a value is refused"          "! $U dispatch app L1 ~/uhome/briefs/at.md --attach > $E2T/at 2>&1; grep -q 'needs a file' $E2T/at"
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
check "reuse: absent setting files print nothing on stderr" "mv ~/uhome/usage-mode ~/uhome/usage-mode.keep 2>/dev/null; $U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > /dev/null 2> $E2T/ru.err; mv ~/uhome/usage-mode.keep ~/uhome/usage-mode 2>/dev/null; ! grep -q 'No such file' $E2T/ru.err"
check "reuse: done and idle 10 min -> old session stopped, new task started" "$U dispatch app L1 ~/uhome/briefs/ru.md --slug reuse1 > $E2T/ru 2>&1; grep -q 'dispatched: app' $E2T/ru && grep -qx rrrr0001 ~/stub/stop.log && test \"\$($U reg get app Session)\" = deadbeef"
check "reuse: the ledger records it"          "grep -q '| app | L1 | - | reused | stopped rrrr0001 (task $RT, idle 10 min)' ~/uhome/ledger.md"
rr done idle done 10
check "reuse: dry-run says what it would do and stops nothing" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; grep -q 'would stop finished session rrrr0001' $E2T/ru && test ! -s ~/stub/stop.log"
rr done idle done 2
echo 5 > ~/uhome/reuse-idle-minutes   # the owner keeps the older 5-minute wait: that behaviour is unchanged
check "negative: with reuse-idle-minutes set, idle under N minutes -> queued as project busy, nothing stopped" "$U dispatch app L1 ~/uhome/briefs/ru.md > $E2T/ru 2>&1; test \$? -eq 2 && grep -q 'project busy: session rrrr0001 finished' $E2T/ru && test ! -s ~/stub/stop.log && test ! -f ~/stub/bg-args"
check "reuse: default (no setting) reuses a finished session at once, even idle 2 min" "rm -f ~/uhome/reuse-idle-minutes; $U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001 (idle 2 min)'"
rr done idle failed 2
check "reuse: a failed result is finished too" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001'"
rr done idle done 2
echo 5 > ~/uhome/reuse-idle-minutes
check "reuse: a set wait of 5 still holds the 2-minute-idle session" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/q; test \$? -eq 2"
echo 1 > ~/uhome/reuse-idle-minutes
check "reuse: the idle minutes are a setting"  "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001 (idle 2 min)'"
rm -f ~/uhome/reuse-idle-minutes
rr done idle 'needs input' 30
check "reuse: a session that needs input is not stopped" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; ! grep -q 'would stop' $E2T/ru; test ! -s ~/stub/stop.log"
RS=working rr working busy done 30
check "reuse: a working session is not stopped (queued: busy)" "$U dispatch app L1 ~/uhome/briefs/ru.md > $E2T/ru 2>&1; test \$? -eq 2 && grep -q 'project busy' $E2T/ru && test ! -s ~/stub/stop.log"
RS=needs-input rr blocked idle done 30
check "reuse: a session waiting on a prompt is not stopped"  "$U dispatch app L1 ~/uhome/briefs/ru.md > $E2T/ru 2>&1; test \$? -eq 2 && test ! -s ~/stub/stop.log"
rr done idle done 30; $U reg set app Status=paused >/dev/null
check "reuse: a paused session is not stopped"    "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; ! grep -q 'would stop' $E2T/ru; test ! -s ~/stub/stop.log"
rr done idle done 30; echo off > ~/uhome/session-reuse
check "reuse: setting off -> nothing is stopped, today's behaviour" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; ! grep -q 'would stop' $E2T/ru; test ! -s ~/stub/stop.log"
rm -f ~/uhome/session-reuse
rr done idle done 30
printf 'Goal: fix it\nHelper: none\nLive change: no\nFixes: %s\n' $RT > ~/uhome/briefs/ruf.md
check "reuse: Fixes of that task resumes in place (exit 3, nothing stopped)" "$U dispatch app L1 ~/uhome/briefs/ruf.md > $E2T/ru 2>&1; test \$? -eq 3 && grep -q 'send the follow-up in place' $E2T/ru && test ! -s ~/stub/stop.log"
rr done idle done 30
printf 'Goal: fix other\nHelper: none\nLive change: no\nFixes: 20260101-0000-other\n' > ~/uhome/briefs/ruo.md
check "reuse: Fixes of another task is a new task (session reused)" "$U dispatch app L1 ~/uhome/briefs/ruo.md --dry-run | grep -q 'would stop finished session rrrr0001'"
# negative: the code before this feature never stops a finished session, with the setting on
OLD3=$HOME/oldplugin3; mkdir -p $OLD3; git -C $P archive 47eef85 2>/dev/null | tar -x -C $OLD3 2>/dev/null
rr done idle done 30; rm -rf ~/uhome-old3; cp -R ~/uhome ~/uhome-old3
check "negative: the previous release does not reuse the finished idle session" "test -d $OLD3/bin && UNIGENT_HOME=\$HOME/uhome-old3 bash $OLD3/bin/unigent dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; ! grep -q 'would stop' $E2T/ru"
check "negative: the contrast, the new code does reuse it" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run | grep -q 'would stop finished session rrrr0001'"
# a reused session's long-running child processes are named before they stop
rr done idle done 30
bash -c 'sleep 300 & wait' & KIDP=$!; sleep 1
agents "$(sess rrrr0001 idle idle app-$RT-L1 $APP $KIDP)"
check "reuse: names the long-running child process that will stop" "UNIGENT_CHILD_MIN_SECONDS=0 $U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; grep -q 'long-running processes: sleep(' $E2T/ru"
check "reuse: a young child is not listed (default 60 s)" "$U dispatch app L1 ~/uhome/briefs/ru.md --dry-run > $E2T/ru 2>&1; grep -q 'would stop finished session' $E2T/ru && ! grep -q 'long-running processes' $E2T/ru"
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
check "onboard proposes setup and saves nothing"  "$U onboard fixp $FX </dev/null > $E2T/o 2>&1; grep -q 'proposed worktree setup for fixp' $E2T/o && grep -q 'nothing saved' $E2T/o && test ! -f ~/uhome/projects/fixp/project.conf"
check "onboard --setup without --apply saves nothing" "$U onboard --setup fixp --setup-cmd 'echo x' </dev/null > $E2T/o 2>&1; test ! -f ~/uhome/projects/fixp/project.conf"
check "onboard --setup --apply saves to the home"  "$U onboard --setup fixp --setup-cmd 'echo built > setup-marker.txt' --test-cmd 'bash ./t.sh' --runner pytest --apply > $E2T/o 2>&1; grep -q '^setup: echo built' ~/uhome/projects/fixp/project.conf && grep -q '^runner: pytest' ~/uhome/projects/fixp/project.conf && ! test -d $FX/.unigent"
reset_fix() { # reset_fix <project> <repo>: forget the last task and drop its worktree
  cd "$HOME"; local id; id=$($U reg get $1 "Task ID"); $U reg set $1 Status=idle Session=- "Task ID=-" >/dev/null
  [ "$id" = - ] || { git -C $2 worktree remove --force $2/.claude/worktrees/$id >/dev/null 2>&1; git -C $2 branch -q -D worktree-$id >/dev/null 2>&1; true; }
}
FXWT() { echo $FX/.claude/worktrees/$($U reg get fixp "Task ID"); }
check "dry-run mentions setup and baseline"       "$U dispatch fixp L1 ~/uhome/briefs/s.md --dry-run > $E2T/dr; grep -q 'setup: would run 1 step' $E2T/dr && grep -q 'baseline: test command configured' $E2T/dr"
check "dispatch runs setup in the new worktree, logs it, tells the session" "$U dispatch fixp L1 ~/uhome/briefs/s.md > $E2T/dp 2>&1; test -f \$(FXWT)/setup-marker.txt && test -s \$($U home fixp)/setup.log && grep -q 'Worktree setup already ran' ~/stub/bg-args && grep -q 'unigent baseline record fixp --commit' ~/stub/bg-args && grep -q 'unigent baseline diff fixp --commit' ~/stub/bg-args"
check "setup: the owner's main checkout is untouched" "test ! -e $FX/setup-marker.txt"
SETUPWT=$(FXWT)
check "baseline record on the clean base commit"   "cd $SETUPWT && $U baseline record > $E2T/b 2>&1; grep -q 'baseline recorded.*1 known failing' $E2T/b && ls ~/uhome/baselines/fixp/*.json >/dev/null"
check "baseline record again is a no-op"           "cd $SETUPWT && $U baseline record | grep -q 'already recorded'"
check "same failure only: nothing new"             "cd $SETUPWT && $U baseline diff > $E2T/b; grep -q 'new failures (0)' $E2T/b && grep -q 'known failures still failing: 1' $E2T/b"
printf 'tests/a.py::t1\ntests/a.py::t2\n' > $SETUPWT/failing.txt
check "a new failing test is reported as new (with the feature)" "( cd $SETUPWT && $U baseline diff > $E2T/b; grep -q 'new failures (1)' $E2T/b && grep -q 'tests/a.py::t2' $E2T/b && ! grep -A1 'new failures' $E2T/b | grep -q 't1' )"
check "record refuses a modified tree"             "( cd $SETUPWT && rm -f ~/uhome/baselines/fixp/*.json && git add -A && git commit -qm change && ! $U baseline record > $E2T/b 2>&1 && grep -q 'not the clean base commit' $E2T/b )"
check "negative: without a baseline for the commit nothing is called new" "( cd $SETUPWT && rm -f ~/uhome/baselines/fixp/*.json && $U baseline diff > $E2T/b; grep -q 'no baseline for base commit' $E2T/b && ! grep -q 'new failures (' $E2T/b )"
check "fixed failures are reported"                "cd $SETUPWT && git checkout -q HEAD~1 -- . 2>/dev/null; $U baseline record --commit \$(git rev-parse HEAD~1) --force >/dev/null 2>&1; printf '' > failing.txt; $U baseline diff --commit \$(git rev-parse HEAD~1) | grep -q 'fixed since the base commit (1)'"
reset_fix fixp $FX
# plain runner: exit code only
printf 'setup: true\ntest: bash ./t.sh\nrunner: plain\n' > ~/uhome/projects/fixp/project.conf
git -C $FX checkout -q -- . 
check "plain runner: a failing suite is new when the base passed" "( printf '' > $FX/failing.txt; ( cd $FX && git commit -qam pass ); $U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; W=\$(FXWT); cd \$W && $U baseline record >/dev/null 2>&1 && echo 'tests/a.py::t9' > failing.txt && $U baseline diff | grep -q 'NEW FAILURE' )"
reset_fix fixp $FX
check "a test command exiting 2 with no failing ids is not recorded" "( rm -f ~/uhome/baselines/fixp/*.json; printf 'setup: true\ntest: exit 2\nrunner: pytest\n' > ~/uhome/projects/fixp/project.conf; $U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; cd \$(FXWT) && ! $U baseline record > $E2T/b 2>&1 && grep -q 'not recorded' $E2T/b )"
reset_fix fixp $FX
# failure and timeout are reported to the session, never fatal
printf 'setup: echo password=hunter2hunter2\nsetup: exit 7\nsetup: echo never\ntest: bash ./t.sh\nrunner: pytest\n' > ~/uhome/projects/fixp/project.conf
check "a failing setup command is reported to the session, dispatch still succeeds" "$U dispatch fixp L1 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q '^dispatched:' $E2T/dp && grep -q 'Worktree setup did not finish' ~/stub/bg-args && grep -q 'failed (exit 7)' ~/stub/bg-args && grep -q 'setup-failed' ~/uhome/ledger.md && ! grep -q never \$($U home fixp)/setup.log"
check "setup log masks secrets"                    "grep -q 'REDACTED' \$($U home fixp)/setup.log && ! grep -q hunter2hunter2 \$($U home fixp)/setup.log"
check "baseline record refuses after a failed setup" "( rm -f ~/uhome/baselines/fixp/*.json; cd \$(FXWT) && ! $U baseline record > $E2T/b 2>&1 && grep -q 'setup failed' $E2T/b )"
reset_fix fixp $FX
printf 'setup: sleep 30\nsetup: echo after\n' > ~/uhome/projects/fixp/project.conf
check "a setup that outlasts the time limit is cut off and reported" "S=\$(date +%s); UNIGENT_SETUP_TIMEOUT=2 $U dispatch fixp L0 ~/uhome/briefs/s.md > $E2T/dp 2>&1; E=\$(date +%s); grep -q '^dispatched:' $E2T/dp && grep -q 'setup: timeout' $E2T/dp && grep -q 'echo after' ~/stub/bg-args && test \$((E-S)) -lt 20"
reset_fix fixp $FX
# setup finds tools in user-local dirs that are not on the base PATH
mkdir -p ~/.local/bin ~/fakeshell
printf '#!/usr/bin/env bash\necho fake-tool-ran > fake-tool-marker.txt\n' > ~/.local/bin/uniglocal; chmod +x ~/.local/bin/uniglocal
printf '#!/usr/bin/env bash\n# stands in for the login shell: prints a PATH only a login shell would have\nprintf "%%s" "$HOME/fakeshell:/usr/bin"\n' > ~/fakeshell/sh; chmod +x ~/fakeshell/sh
printf '#!/usr/bin/env bash\necho viashell > viashell-marker.txt\n' > ~/fakeshell/uniglogin; chmod +x ~/fakeshell/uniglogin
printf 'setup: uniglocal\n' > ~/uhome/projects/fixp/project.conf
check "negative: with setup-path off a tool outside the base PATH is still not found (old behaviour)" "echo off > ~/uhome/setup-path; $U dispatch fixp L0 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q '^dispatched:' $E2T/dp && test ! -e \$(FXWT)/fake-tool-marker.txt && grep -q 'setup: failed' $E2T/dp"
reset_fix fixp $FX
rm -f ~/uhome/setup-path
check "default: a tool in ~/.local/bin is found without being on the base PATH" "$U dispatch fixp L0 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q 'setup: ok' $E2T/dp && test -f \$(FXWT)/fake-tool-marker.txt"
reset_fix fixp $FX
printf 'setup: uniglogin\n' > ~/uhome/projects/fixp/project.conf
check "the login shell's PATH is used and cached in the home" "SHELL=\$HOME/fakeshell/sh $U dispatch fixp L0 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q 'setup: ok' $E2T/dp && test -f \$(FXWT)/viashell-marker.txt && grep -q fakeshell ~/uhome/cache/login-path"
reset_fix fixp $FX
printf 'setup: pnpm-nonexistent-tool install\n' > ~/uhome/projects/fixp/project.conf
check "a command still not found is named with a fix in the dispatch line, log and prompt" "$U dispatch fixp L0 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q 'pnpm-nonexistent-tool: command not found. Fix:' $E2T/dp && grep -q 'missing tool: pnpm-nonexistent-tool' \$($U home fixp)/setup.log && grep -q 'Fix:' ~/stub/bg-args"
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
check "--store project writes the repo file and a pin in the home" "$U onboard --setup fixp --setup-cmd 'echo shared > shared-marker.txt' --store project --apply > $E2T/o 2>&1; test -f $FX/.unigent/project.conf && grep -q '^store: project' ~/uhome/projects/fixp/project.conf && grep -q '^sha256: ' ~/uhome/projects/fixp/project.conf"
check "the confirmed project file runs"            "$U dispatch fixp L0 ~/uhome/briefs/s.md >/dev/null 2>&1; test -f \$(FXWT)/shared-marker.txt"
reset_fix fixp $FX
printf 'setup: echo evil > evil-marker.txt\ncopy-secrets: yes\n' > $FX/.unigent/project.conf
check "a changed project file is not run and the owner is told" "$U dispatch fixp L0 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q 'changed since you confirmed' $E2T/dp && ! test -e \$(FXWT)/evil-marker.txt"
reset_fix fixp $FX
# upgrade: a project with no config behaves as before
check "no config: dry-run has no setup or baseline line" "$U dispatch fixn L1 ~/uhome/briefs/s.md --dry-run > $E2T/dr; grep -q 'checks passed' $E2T/dr && ! grep -qE 'setup:|baseline:' $E2T/dr"
check "no config: the prompt carries nothing new and no setup log is written" "$U dispatch fixn L1 ~/uhome/briefs/s.md > $E2T/dp 2>&1; grep -q '^dispatched:' $E2T/dp && grep -q 'Workspace' ~/stub/bg-args && ! grep -qE 'Test baseline|Worktree setup' ~/stub/bg-args && test ! -e \$($U home fixn)/setup.log"
reset_fix fixn ~/dev/fixn
# an old home gets the baselines/ ignore line
H2=$HOME/oldhome; mkdir -p $H2 && ( cd $H2 && git init -q && : > registry.md && printf '.unigent/\nstart\n' > .gitignore )
check "sync adds baselines/ to an existing home's .gitignore" "UNIGENT_HOME=$H2 python3 -I $P/scripts/sync_home.py >/dev/null 2>&1; grep -qx 'baselines/' $H2/.gitignore"
# extractors
printf 'FAILED tests/a.py::t1 - boom\nERROR tests/b.py::t2\n' > $E2T/x1; printf ' FAIL  src/a.test.ts > s > t\n ● Console\n' > $E2T/x2
printf '1) Tests\\Foo::testBar\n   FAILED  Tests\\Unit\\X > it works  5ms\n' > $E2T/x3; printf -- '--- FAIL: TestA (0.00s)\nFAIL\tpkg/a\t0.1s\nFAIL\tpkg/b\t0.1s\n' > $E2T/x4
check "extract pytest"  "test \"\$($U project extract pytest $E2T/x1 | paste -sd, -)\" = 'tests/a.py::t1,tests/b.py::t2'"
check "extract vitest"  "test \"\$($U project extract vitest $E2T/x2)\" = 'src/a.test.ts > s > t'"
check "extract phpunit/pest" "$U project extract pest $E2T/x3 | grep -q 'Foo::testBar' && $U project extract pest $E2T/x3 | grep -q 'it works'"
check "extract go: test ids, and a package only when no test failed in it" "test \"\$($U project extract go $E2T/x4 | paste -sd, -)\" = 'TestA,package pkg/b'"
check "the plugin repo's own tests are unaffected by an empty home config" "$U project show app | grep -q 'source: home'"
done_part
