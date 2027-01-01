#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 97-adapters
# The adapter interface with a stub `agy`: dispatch, dashboard, result, question and reply, stop, carrying a task
# from one tool to the other, the push guard, and every refusal (with nothing launched).
. "$(dirname "$0")/common.sh"
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null
echo green > ~/uhome/usage-mode; echo 99 > ~/uhome/daily-cap
export UNIGENT_WATCHDOG_INTERVAL=1 UNIGENT_AGY_START_WAIT=20

# stub agy: loads the workspace guard hooks as agy does, then plays one headless turn.
#   ~/stub/agy-noguard  hooks not loaded     ~/stub/agy-sleep  keeps running     ~/stub/agy-answer  its final message
cat > ~/stub/agy <<'S'
#!/usr/bin/env python3
import json, os, subprocess, sys, time, uuid
stub = os.path.expanduser("~/stub")
args = sys.argv[1:]
json.dump(args, open(stub + "/agy-args", "w"))
open(stub + "/agy-env", "w").write("".join(f"{k}={os.environ.get(k, '')}\n" for k in ("GIT_ALLOW_PROTOCOL", "GH_TOKEN")))
def has(n): return os.path.exists(f"{stub}/{n}")
if not has("agy-noguard"):
    hooks = json.load(open(".agents/plugins/unigent-guard/hooks.json"))["unigent-guard"]
    subprocess.run(["sh", "-c", hooks["PreInvocation"][0]["command"]], input="{}", text=True, capture_output=True)
sid = args[args.index("--conversation") + 1] if "--conversation" in args else str(uuid.uuid4())
print(json.dumps({"event": "init", "conversation_id": sid}), flush=True)
while has("agy-sleep"):
    time.sleep(0.2)
answer = open(stub + "/agy-answer").read() if has("agy-answer") else "Status: done\nSummary: stub agy did it token=abcdefghijklmnop"
task = args[args.index("--add-dir") + 1].rstrip("/").split("/")[-1]
d = f".agent/tasks/{task}"
os.makedirs(d, exist_ok=True)
open(f"{d}/result.md", "w").write("# Task result\n" + answer + "\n")
open(f"{d}/progress.md", "w").write("done: step one\n")
print(json.dumps({"event": "result", "result": {"status": "SUCCESS", "response": "# Task result\n" + answer}}), flush=True)
S
chmod +x ~/stub/agy

printf 'Goal: agy hello\nDone when: x\nHelper: none\nLive change: no\n' > ~/uhome/briefs/a.md
cp $P/templates/task-brief.md ~/uhome/briefs/t.md
quiet() { rm -f ~/stub/agy-args ~/stub/bg-args; $U reg set app Status=idle Session=- >/dev/null; }
tasks() { ls $CD/unigent/tasks 2>/dev/null | wc -l | tr -d ' '; }
short() { $U reg get app Session; }
tid() { $U reg get app "Task ID"; }
until_status() { for i in $(seq 100); do [ "$($U reg get app Status)" = "$1" ] && return 0; sleep 0.2; done; return 1; }
refused() { # refused <words> <dispatch args...>: refused with them, and nothing launched, written or recorded
  local words=$1 n l; shift; quiet; n=$(tasks); l=$(grep -c . ~/uhome/ledger.md)
  ! $U dispatch "$@" > $E2T/r 2>&1 && grep -qi -- "$words" $E2T/r && [ ! -f ~/stub/agy-args ] && [ ! -f ~/stub/bg-args ] \
    && [ "$(tasks)" = "$n" ] && [ "$(grep -c . ~/uhome/ledger.md)" = "$l" ] || { cat $E2T/r; return 1; }
}

check "tools: lists both and what agy cannot do" "$U tools > $E2T/t && grep -q 'claude: installed' $E2T/t && grep -q 'agy: installed' $E2T/t && grep -q 'live-message no' $E2T/t && grep -q 'push no' $E2T/t"
check "claude dispatch writes no Tool change" "quiet; $U dispatch app L1 ~/uhome/briefs/a.md --slug c-one >/dev/null && test \"\$($U reg get app Tool)\" = claude && grep -q progress.md ~/stub/bg-args"

check "agy: unknown tool refused, nothing launched" "refused 'not supported yet' app L1 ~/uhome/briefs/a.md --tool codex"
mv ~/stub/agy ~/stub/agy.off
check "agy: not installed refused, nothing launched" "refused 'not installed' app L1 ~/uhome/briefs/a.md --tool agy"
mv ~/stub/agy.off ~/stub/agy
check "agy: L3 refused" "refused 'does not support L3' app L3 ~/uhome/briefs/a.md --tool agy --approved"
printf 'Goal: h\nDone when: x\nHelper: plan\n' > ~/uhome/briefs/hp.md
check "agy: a helper is refused" "refused 'does not support helpers' app L2 ~/uhome/briefs/hp.md --tool agy"
printf 'Goal: ship\nDone when: deploy to production\n' > ~/uhome/briefs/d.md
check "agy: a deploy task is refused" "refused 'deploy guard' app L1 ~/uhome/briefs/d.md --tool agy"
check "agy: the brief template's own lines are not a deploy" "quiet; $U dispatch app L1 ~/uhome/briefs/t.md --tool agy --dry-run | grep -q 'checks passed'"
touch ~/stub/agy-noguard
check "agy: guard hooks not loaded means no task" "quiet; n=\$(tasks); ! $U dispatch app L1 ~/uhome/briefs/a.md --tool agy --slug noguard > $E2T/g 2>&1; grep -q 'did not load the unigent guard' $E2T/g && test \$(tasks) = \$n && test \"\$($U reg get app Session)\" = - && ! ls -d ~/dev/app/.claude/worktrees/*noguard* 2>/dev/null"
rm ~/stub/agy-noguard

check "agy: brief Tool line dispatches to agy" "quiet; printf 'Goal: agy hello\nDone when: x\nTool: agy\n' > ~/uhome/briefs/tl.md && $U dispatch app L1 ~/uhome/briefs/tl.md --slug a-one > $E2T/o && grep -q 'tool agy' $E2T/o && test ! -f ~/stub/bg-args"
T1=$(tid); S1=$(short); WT=$(cat $CD/unigent/tasks/$T1/worktree.txt)
check "agy: finishes from the process exit" "until_status idle && grep -q '| $T1 | app | L1 | .* | finished |' ~/uhome/ledger.md"
check "agy: registry Tool column and dashboard" "test \"\$($U reg get app Tool)\" = agy && $U status > $E2T/s && grep -E '^ app +[a-z-]+ +↑ Antigravity +L1 ' $E2T/s && grep -q '^tools: .*↑ Antigravity 1' $E2T/s && grep -q 'stub agy did it' $E2T/s && grep -q 'not supported' $E2T/s"
check "agy: result and progress reach the task folder, secrets masked" "test -f $CD/unigent/tasks/$T1/result.md && test -f $CD/unigent/tasks/$T1/progress.md && ! grep -r abcdefghijklmnop ~/uhome"
check "agy: prompt asks for no push, fetch or helper" "grep -q 'guard refuses every push' ~/stub/agy-args && grep -q 'cannot reach any git remote' ~/stub/agy-args && ! grep -q 'push only this task' ~/stub/agy-args && ! grep -q 'EnterWorktree' ~/stub/agy-args"
check "agy: env blocks git transports and gh" "grep -qx GIT_ALLOW_PROTOCOL=none ~/stub/agy-env && grep -qx GH_TOKEN=unigent-blocked ~/stub/agy-env"
check "agy: the guard leaves with the run" "test ! -e $WT/.agents/plugins/unigent-guard"
touch ~/stub/agy-sleep; quiet; $U dispatch app L1 ~/uhome/briefs/a.md --tool agy --slug a-guard >/dev/null; WT=$(cat $CD/unigent/tasks/$(tid)/worktree.txt)
check "agy: the guard is git-ignored while it runs" "test -f $WT/.agents/plugins/unigent-guard/hooks.json && test -z \"\$(git -C $WT status --porcelain | grep .agents)\""

H=$WT/.agents/plugins/unigent-guard/hooks.json
verdict() { # verdict <tool name> <args json>: what the installed hook answers
  printf '{"toolCall":{"name":"%s","args":%s},"cwd":"%s"}' "$1" "$2" "$WT" \
    | sh -c "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["unigent-guard"]["PreToolUse"][0]["hooks"][0]["command"])' $H)"
}
deny() { verdict "$@" | grep -q '"deny"'; }
cmd() { printf '{"CommandLine":"%s"}' "$1"; }
check "guard: any push is denied" "deny run_command '$(cmd 'git push -u origin feature/x')' && deny run_command '$(cmd 'git -C . push')' && deny run_command '$(cmd "bash -c 'git push'")'"
check "guard: gh, unigent push and env tampering are denied" "deny run_command '$(cmd 'gh pr create')' && deny run_command '$(cmd 'unigent push app')' && deny run_command '$(cmd 'env -u GIT_ALLOW_PROTOCOL git fetch')'"
check "guard: ordinary commands pass" "! deny run_command '$(cmd 'git commit -m x')' && ! deny run_command '$(cmd 'unigent proof build .agent/x')' && ! deny write_file '{\"TargetFile\":\"src/a.txt\"}'"
check "guard: asking, MCP and unknown tools are denied" "deny ask_question '{}' && deny call_mcp_tool '{\"ServerName\":\"gh\"}' && deny invoke_subagent '{}' && deny brand_new_tool '{}'"
check "guard: it cannot edit itself or the home" "deny write_file '{\"TargetFile\":\".agents/hooks.json\"}' && deny edit_file '{\"AbsolutePath\":\"$HOME/uhome/registry.md\"}'"
check "guard: an unreadable call is denied" "echo garbage | sh -c \"\$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[\"unigent-guard\"][\"PreToolUse\"][0][\"hooks\"][0][\"command\"])' $H)\" | grep -q deny"
$U pause app >/dev/null; rm ~/stub/agy-sleep

printf 'Status: needs input\nSummary: which colour\nQuestion: red or blue?\n- red: a\n- blue: b\n' > ~/stub/agy-answer
check "agy: a question shows as needs-input" "quiet; $U dispatch app L1 ~/uhome/briefs/a.md --tool agy --slug a-ask >/dev/null && until_status needs-input && $U questions > $E2T/q && grep -q 'red or blue' $E2T/q"
T2=$(tid); S2=$(short); rm ~/stub/agy-answer; touch ~/stub/agy-sleep
check "agy: reply resumes the conversation" "$U reply app red > $E2T/rp && grep -q resumed $E2T/rp && grep -q '\"--conversation\"' ~/stub/agy-args && test \$($U reg get app Status) = working && test ! -f $CD/unigent/tasks/$T2/result.md && test -f $CD/unigent/tasks/$T2/result-previous.md"
check "agy: working on the dashboard" "$U status | grep -E '^ app +working +↑ Antigravity +L1 '"
check "agy: a working task is not continued elsewhere" "! $U dispatch app L1 ~/uhome/briefs/a.md --continue-task $T2 > $E2T/w 2>&1; grep -q 'still working' $E2T/w"
check "agy: pause stops the run" "$U pause app >/dev/null && sleep 1 && test \$($U reg get app Status) = paused && ! pgrep -f \"$HOME/uhome/.unigent/agy/run-\" >/dev/null"
rm ~/stub/agy-sleep

check "switch: an agy conversation does not resume on claude" "! $U dispatch app L1 ~/uhome/briefs/a.md --resume --tool claude > $E2T/x 2>&1; grep -q 'continue-task' $E2T/x"
rm -f ~/stub/bg-args
check "switch: agy task carried on in claude, same worktree" "$U dispatch app L1 ~/uhome/briefs/a.md --continue-task $T2 >/dev/null && test \$(tid) = $T2 && grep -q 'carrying on a task' ~/stub/bg-args && grep -qx $T2 ~/stub/bg-args && test \$($U reg get app Tool) = claude && test -d \$(cat $CD/unigent/tasks/$T2/worktree.txt)"
S3=$(short); agents "$(sess $S3 done idle app-$T2-L1 $WT)"
check "switch: claude task carried on in agy" "$U dispatch app L1 ~/uhome/briefs/a.md --continue-task $T2 --tool agy >/dev/null && test \$(tid) = $T2 && until_status idle && test \$($U reg get app Tool) = agy"
rm -f ~/stub/agents.json
printf 'Goal: live\nDone when: x\nLive change: yes\n' > $CD/unigent/tasks/$T1/brief-9999.md
check "switch: a deploy task cannot be carried to agy with a short brief" "refused 'deploy guard' app L1 ~/uhome/briefs/a.md --continue-task $T1 --tool agy"
rm $CD/unigent/tasks/$T1/brief-9999.md

printf '#!/usr/bin/env bash\ncase "$*" in *"agents --json"*) exit 1 ;; esac\n' > $E2T/claude-down; chmod +x $E2T/claude-down
mkdir -p $E2T/down && cp $E2T/claude-down $E2T/down/claude
check "listing: claude not answering is not an empty list" "PATH=$E2T/down:\$PATH bash -c '. $P/scripts/lib.sh; ! agents_raw --all'"
check "tools on the dashboard: an unknown or missing value still reads" "$U reg set app Tool=codex >/dev/null && $U status > $E2T/u && grep -qE '^ app +[a-z-]+ +[?] codex +L1 ' $E2T/u && grep -q '^tools: .*[?] codex 1' $E2T/u && $U reg set app Tool=- >/dev/null && $U status | grep -qE '^ app +[a-z-]+ +◆ Claude Code +L1 '"
check "tools on the dashboard: a narrow terminal wraps, nothing cut or too wide" "COLUMNS=40 $U status > $E2T/n && grep -q '◆ Claude Code · L1 · ' $E2T/n && sed -n '/^ Project/,/^\$/p' $E2T/n | python3 -c 'import sys; sys.exit(any(len(l.rstrip(chr(10))) > 40 for l in sys.stdin))'"
$U reg set app Tool=agy >/dev/null
check "cleanup keeps a fresh finished agy session, removes it when asked" "$U cleanup app >/dev/null && test ! -f ~/stub/rm.log"
done_part
