#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 50-live-resume
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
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
check "unmerged live change is not listed"   "$U status | tee $E2T/p3 >/dev/null; ! grep -q 'not confirmed' $E2T/p3"
git -C $LC merge -q --no-ff feature/live-one -m "merge live" && git -C $LC merge -q --ff-only feature/plain-one 2>/dev/null || git -C $LC merge -q --no-ff feature/plain-one -m "merge plain"
check "merged live change is listed as merged, not confirmed" "$U status | tee $E2T/p3 >/dev/null; grep -q 'merged, not confirmed' $E2T/p3 && grep -q '20260101-0001-live' $E2T/p3"
check "a merged non-live task is not listed"  "! grep '^  lcapp' $E2T/p3 | grep -q 20260101-0002-plain"
check "no host CLI or remote: build is unknown" "grep '20260101-0001-live' $E2T/p3 | grep -q 'build: unknown'"
check "listing points to handoff.md for how to check" "grep '20260101-0001-live' $E2T/p3 | grep -q 'handoff.md'"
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
check "lessons dry run writes and marks nothing" "$U lessons --dry-run | tee $E2T/l1 | grep -q '7 unreviewed, 4 after removing duplicates' && ! test -d ~/uhome/knowledge/proposals && ! grep -q 'proposed' ~/uhome/knowledge/inbox.md"
check "lessons dedupes, groups and writes proposals" "$U lessons >$E2T/l2 && D=\$(ls -d ~/uhome/knowledge/proposals/*) && test -f \$D/project-lcapp.md && test -f \$D/group-clientg.md && ls \$D | grep -q '^pattern-pin-the-node-version' && test \$(grep -c 'linter' \$D/project-lcapp.md) -eq 1"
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
check "report: tasks, levels and days"  "RP --since 2026-05-01 | tee $E2T/r1 | grep -q 'Tasks: 3 dispatched (L1 2, L2 1)' && grep -q 'Per day: 05-04 2, 05-05 1' $E2T/r1"
check "report: outcomes and time to result" "grep -q 'Outcomes: done 2, needs-input 1' $E2T/r1 && grep -q 'Time to result (median): L1 40 min, L2 60 min' $E2T/r1"
check "report: queue reasons, follow-ups, pushes, lessons" "grep -q 'Queued: 4 (project busy 3, daily cap 1)' $E2T/r1 && grep -q 'Follow-up rounds: 2 on 1 task' $E2T/r1 && grep -q 'Pushes: 1' $E2T/r1 && grep -q 'Unreviewed lessons: 11' $E2T/r1"
check "report: suggestions from clear patterns" "grep -q 'queued because the project was busy' $E2T/r1 && grep -q '2 pull requests had conflicts' $E2T/r1 && grep -q '11 lessons wait' $E2T/r1"
check "report: --since leaves older rows out" "! grep -q 'L3' $E2T/r1 && UNIGENT_HOME=$RH $U report | grep -q 'L3 1'"
check "report holds counts only, no content" "! grep -qiE 'lesson [0-9]|feature/x|s3' $E2T/r1"
check "report: no suggestion when nothing stands out" "printf '| Date | Time | Task ID | Project | Level | Model | Event | Outcome |\n| --- | --- | --- | --- | --- | --- | --- | --- |\n| 2026-05-04 | 10:00 | t-a | p1 | L1 | sonnet | dispatched | s1 |\n' > $RH/ledger.md; : > $RH/knowledge/inbox.md; RP | grep -q 'none, nothing stands out'"
# short results
check "result template asks for short fields" "$U template task-result | grep -q 'at most 2 sentences' && $U template task-result | grep -q 'at most 3 lines' && $U template task-result | grep -q 'real decisions'"
check "brief and result ask the first-deploy question" "$U template task-brief | grep -q 'first deploy with no manual steps (caches, migrations, settings)' && $U template task-result | grep -q 'first deploy with no manual steps'"
check "orchestrator has the 5-line report" "grep -q 'Changed:' $P/templates/orchestrator.md && grep -q 'Decide:' $P/templates/orchestrator.md"
printf 'Status: needs input\nSummary: Two sentences. Here.\nEvidence: ran tests, 3 failed\nQuestion: Which one?\n- a: first\n- b: second\nOpen questions: pick\nNext step: wait\n' > $E2T/short-result.md
check "pr body parser works with short fields" "python3 -I $P/scripts/pr.py body $E2T/short-result.md | grep -q 'Two sentences'"
check "result parsers read the short fields" "python3 -I -c \"import sys; sys.path.insert(0,'$P/scripts/hooks'); import hook; t=open('$E2T/short-result.md').read(); assert hook.field(t,'Summary')=='Two sentences. Here.' and hook.is_result(t) and hook.outcome(t)=='needs-input'\""
check "trial-report still runs with the new ledger rows" "$U trial-report | grep -q 'Plan-critic trial'"
check "dispatch prompt asks for short results" "grep -q 'Summary at most 2 sentences' $P/scripts/dispatch.sh"

# auto-resume after a transient network/API error (default on; `auto-resume: off` in the home restores the old behaviour)
ARTASK=20260104-0000-netfail; ARERR='API Error: request failed: getaddrinfo ENOTFOUND api.example.test'
export UNIGENT_AUTORESUME_UNIT=0   # backoff minutes count as 0 seconds in tests
await() { local i; for i in $(seq 1 60); do eval "$1" && return 0; sleep 0.1; done; return 1; }
arrows() { grep -c "| $ARTASK | app | .* | $1 |" ~/uhome/ledger.md || true; }
arfresh() { # a task session that just ended its turn: registry says working, Claude Code lists it as finished
  sed -i.bak "/| $ARTASK | app |/d" ~/uhome/ledger.md; rm -f ~/uhome/ledger.md.bak ~/uhome/auto-resume ~/uhome/auto-resume-delays ~/stub/bg-args ~/stub/stop.log ~/uhome/.unigent/autoresume/app.pid ~/uhome/.unigent/autoresume/app.dddd0001.due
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
due_file() { echo ~/uhome/.unigent/autoresume/app.dddd0001.due; }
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
$U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/x.md >/dev/null 2>&1; cp ~/stub/bg-args $E2T/prompt-apoff 2>/dev/null || : > $E2T/prompt-apoff
check "approval: default (no file) leaves the prompt as today" "grep -q 'Level rules' $E2T/prompt-apoff && ! grep -qi 'signed approval' $E2T/prompt-apoff && test ! -f ~/uhome/.unigent/approval.key"
APTASK=$($U reg get app 'Task ID'); APDIR=$(cd ~/dev/app && cd "$(git rev-parse --git-common-dir)" && pwd -P)/unigent/tasks/$APTASK
check "approval: off verifies nothing and --verify fails without a record" "test -d $APDIR && ! $U approve --verify $APDIR"
echo signed > ~/uhome/approval; $U reg set app Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch app L1 ~/uhome/briefs/x.md >/dev/null 2>&1; cp ~/stub/bg-args $E2T/prompt-apon 2>/dev/null || : > $E2T/prompt-apon
check "approval: signed adds the rule with the exact command" "grep -q 'Signed approval is on' $E2T/prompt-apon && grep -q 'unigent approve app' $E2T/prompt-apon && grep -q 'NOT approval' $E2T/prompt-apon"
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
timed() { local s=$(date +%s); env PATH=$HOME/slowbin:$PATH GIT_SSH_COMMAND=$HOME/slowbin/ssh "$@" > $E2T/slow 2>&1; echo $(( $(date +%s) - s )) > $E2T/slow.s; }
timed env UNIGENT_FETCH_TIMEOUT=2 UNIGENT_BUILD_TIMEOUT=2 UNIGENT_STATUS_WAIT=30 $U status
check "negative: a slow fetch is cut off and reported"  "test \$(cat $E2T/slow.s) -le 20 && grep -q 'cleanup: slowp: skipped: fetch of origin/main took over 2s' $E2T/slow"
check "negative: a slow CI lookup is skipped and said"  "grep -q 'build: skipped (gh took over 2s)' $E2T/slow"
mkdir -p ~/uhome/hooks; printf '#!/usr/bin/env bash\nsleep 8\n' > ~/uhome/hooks/after-merge.slow; chmod +x ~/uhome/hooks/after-merge.slow
[ ! -f ~/uhome/hooks/after-merge ] || mv ~/uhome/hooks/after-merge $E2T/after-merge.keep; mv ~/uhome/hooks/after-merge.slow ~/uhome/hooks/after-merge
HT=$SL/.git/unigent/tasks/20260101-0001-hook; mkdir -p $HT; printf 'Status: done\n' > $HT/result.md; echo feature/hooked > $HT/branch.txt
( cd $SL && git checkout -q -b feature/hooked && git commit -q --allow-empty -m work && git checkout -q main && git merge -q --ff-only feature/hooked && git update-ref refs/remotes/origin/main HEAD )
timed env UNIGENT_FETCH_TIMEOUT=1 UNIGENT_BUILD_TIMEOUT=1 UNIGENT_STATUS_WAIT=1 $U status
check "negative: status does not wait for slow cleanup" "test \$(cat $E2T/slow.s) -le 7 && grep -q 'still running after 1s' $E2T/slow && grep -q slowp $E2T/slow"
sleep 12; timed env UNIGENT_FETCH_TIMEOUT=1 UNIGENT_BUILD_TIMEOUT=1 UNIGENT_STATUS_WAIT=30 $U status
check "the next status shows what the background run did" "grep -q 'slowp: task 20260101-0001-hook merged.*after-merge hook ok' $E2T/slow"
rm -f ~/uhome/hooks/after-merge; [ ! -f $E2T/after-merge.keep ] || mv $E2T/after-merge.keep ~/uhome/hooks/after-merge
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
done_part
