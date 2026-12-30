#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 95-tokens
# The token-saving changes: compact windows, shorter output, `unigent result`, the orchestrator rules, the quiet
# questions hook, bundled skills left out of task sessions and `unigent report --tokens`.
. "$(dirname "$0")/common.sh"
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null
echo 99 > ~/uhome/daily-cap
SET=$HOME/uhome/.claude/settings.json
key() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("autoCompactWindow","missing"))' "$SET"; }
setkey() { python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d.pop("autoCompactWindow",None); sys.argv[2] and d.update(autoCompactWindow=int(sys.argv[2])); json.dump(d,open(p,"w"))' "$SET" "$1"; }
synch() { bash $P/scripts/hooks/sync-home.sh; }

# 1. the orchestrator's compact window
check "tokens: a new home compacts at 150000" "test \$(key) = 150000 && grep -qF 'Bash(unigent result:*)' $SET"
setkey ""; check "tokens: sync adds the window to an existing home" "synch; test \$(key) = 150000"
setkey 400000; check "tokens: negative: an owner's own window survives a sync" "synch; synch; test \$(key) = 400000"

# 2 and 6. what a task session is started with
settings() { python3 -c 'import json,os,sys; a=open(os.path.expanduser("~/stub/bg-args")).read().split("\n"); s=json.loads(a[a.index("--settings")+1]); sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
brief "tokens" "Helper: none"; go L1 plain >/dev/null
check "tokens: task session compacts at 250000, keeps 12000 characters of output" "settings 's[\"autoCompactWindow\"] == 250000 and s[\"bashOutputMaxChars\"] == 12000'"
off() { settings "all(s['skillOverrides'].get(k) == 'off' for k in '$1'.split()) and 'disableBundledSkills' not in s"; }
check "tokens: bundled skills are left out" "off 'dataviz run loop init claude-api code-review update-config' && ! grep -qE -- '--bare|--disable-slash-commands|syncClaudeAiSkills' ~/stub/bg-args"
brief "run the tests, then loop over the files and fix the init step in tests/run" "Helper: none"; go L1 words >/dev/null
check "tokens: everyday words keep no bundled skill" "off 'run loop init'"
brief "use the skill \`loop\`. Skill: verify" "Helper: none"; go L1 written >/dev/null
check "tokens: a skill written as 'skill NAME' stays" "settings '\"loop\" not in s[\"skillOverrides\"] and \"verify\" not in s[\"skillOverrides\"] and \"run\" in s[\"skillOverrides\"]'"
brief "chart it with dataviz, then use the /run skill" "Helper: none"; go L1 named2 >/dev/null
check "tokens: negative: workflow-authoring is never turned off" "settings '\"workflow-authoring\" not in s[\"skillOverrides\"]'"
brief "chart it with dataviz, then use the /run skill" "Helper: none"; go L1 named >/dev/null
check "tokens: a skill the brief names stays" "settings '\"dataviz\" not in s[\"skillOverrides\"] and \"run\" not in s[\"skillOverrides\"] and s[\"skillOverrides\"][\"loop\"] == \"off\" and s[\"skillOverrides\"][\"claude-api\"] == \"off\"'"
check "tokens: plugin skills are never turned off" "settings 'not [k for k in s[\"skillOverrides\"] if \":\" in k or \"unigent\" in k]'"
TID2=$($U reg get app "Task ID"); SHORT=$($U reg get app Session)
agents "$(sess $SHORT done "" app-$TID2-L1 $APP)"; rm -f ~/stub/bg-args; $U reply app "go on" >/dev/null 2>&1
check "tokens: a resumed session gets the same settings" "settings 's[\"autoCompactWindow\"] == 250000 and \"dataviz\" not in s[\"skillOverrides\"]'"
rm -f ~/stub/agents.json

# 3. unigent result
T=$APP/.git/unigent/tasks/$TID2; mkdir -p $T/proof
printf '# Task result\nStatus: needs input\nSummary: did it.\nEvidence: 3 checks passed\nFiles changed: a, b\nBranch: feature/x\nVerify: open localhost:1\nQuestion: Ship it or wait?\n- ship: go now\n- wait: hold\nOpen questions: none\nNext step: answer\nLesson candidate: keep out\n' > $T/result.md
: > $T/proof/screenshots.pdf
check "tokens: result prints the report's lines" "$U result app > $E2T/r && grep -qx 'app · $TID2' $E2T/r && grep -qx 'Status: needs input' $E2T/r && grep -qx 'Summary: did it.' $E2T/r && grep -qx 'Checks: 3 checks passed' $E2T/r && grep -qx 'Question: Ship it or wait?' $E2T/r && grep -qx -- '- wait: hold' $E2T/r && grep -qx 'Next: answer' $E2T/r && grep -qx 'Verify: open localhost:1' $E2T/r && grep -q '^Proof: .*proof/screenshots.pdf' $E2T/r"
check "tokens: negative: result leaves the rest out" "! grep -qE 'Files changed|keep out|Decide' $E2T/r"
check "tokens: result takes a task ID" "$U result app $TID2 | grep -qx 'Status: needs input'"
check "tokens: negative: result refuses an unknown task or project" "! $U result app 20200101-0000-none && ! $U result nothing"
printf 'Status: needs input\nEvidence: ran curl\n- status: 200 on /health\n- verify: passed\nQuestion: How to proceed?\n- branch: keep it apart\n- wait: hold\n' > $T/result.md
check "tokens: negative: a bullet inside a field is not a new field" "$U result app > $E2T/r && grep -qx 'Status: needs input' $E2T/r && grep -qx -- '- status: 200 on /health' $E2T/r && grep -qx -- '- branch: keep it apart' $E2T/r && grep -qx -- '- wait: hold' $E2T/r && ! grep -qE '^(Branch|Verify):' $E2T/r"
printf -- '- Status: done\n- Summary: listed\n' > $T/result.md
check "tokens: result reads a bulleted result" "$U result app | grep -qx 'Summary: listed'"
rm $T/result.md; rm -rf $APP/.agent $APP/.claude/worktrees/*/.agent/tasks/$TID2
check "tokens: result says when there is none" "$U result app | grep -qx 'No result yet.'"

# 4. orchestrator rules: what moved is still there, and reaches the home
O=$P/templates/orchestrator.md; PR=$P/templates/orchestrator-procedures.md
check "tokens: rules use unigent result and say what to spend" "grep -q 'unigent result <project>' $O && grep -q 'more than 3 investigation' $O && grep -q '^# Compact instructions' $O && grep -q 'open question word for word' $O && grep -q 'no text to the owner' $O && grep -q 'break of over an hour' $O"
check "tokens: dispatch-time rules stay in the main file" "grep -q 'setup: failed|timeout' $O"
check "tokens: compact instructions close the file" "test \"\$(grep -E '^##? ' $O | tail -1)\" = '# Compact instructions'"
check "tokens: the rules file is smaller" "test \$(wc -c < $O) -lt 25000"
check "tokens: procedures reach the home" "synch; cmp -s $PR ~/uhome/.unigent/procedures.md && grep -q 'procedures.md' ~/uhome/.unigent/orchestrator.md"
refs() { python3 -c 'import re,sys; o=open(sys.argv[1]).read(); h=re.findall(r"^## (.+)$", open(sys.argv[2]).read(), re.M); bad=[m for m in re.findall(r"procedures: ([A-Z][^\n]{0,40})", o) if not m.startswith(tuple(h)) and not m.startswith("X\"")]; print(bad); sys.exit(1 if bad else 0)' $O $PR; }
check "tokens: every section the rules point at exists" "refs"
has() { cat $O $PR | grep -qF -- "$1"; }
kept() {
  local r
  for r in 'You do not do project work yourself' 'No credentials, tokens, personal or client data' 'Never dispatch to the workspace folder itself' \
    'Ask the owner first and state the expected 3x to 15x token cost' 'only when the owner has approved that plan' 'never mark it light to save time' \
    'never change it unasked' 'Never stop a live session to resume it' 'never discard them yourself' 'push the base branch only if they asked' \
    'you never promote, edit or prune' 'Never run `unigent approve` yourself' 'never for them, and never guess an option' 'Never use `--context` to choose' \
    'do not pause a session the owner did not ask' 'never change it yourself' 'get a yes before you dispatch' 'never from memory' \
    'never change either yourself' 'Never deploy, delete or change production' 'Never push on your own initiative' 'Never merge it' \
    'Do not start sessions any way other than' 'only when the owner asks' 'Never change the mode yourself' 'client contracts' \
    'no tokens or passwords in it' 'Never run a login yourself' 'never copy a real `.env`' 'Never save it unasked' 'never guess them from the parent folder' \
    'Only the owner grants trust' 'Never confirm for the owner' 'never create or edit that hook' 'Nothing crosses client groups' \
    'do not paste logs' 'tell the owner which command and where the log is' 'only when no session is working' 'procedures: Proof'; do
    has "$r" || { echo "missing: $r"; return 1; }
  done
}
check "tokens: negative: no rule was lost" "kept"

# 5. the questions hook speaks only when something is new
rm -f ~/uhome/history/.questions-seen
ask() { # ask <id> <question>: app has a session <id> waiting with a question
  mkdir -p ~/.claude/projects/q; $U reg set app Status=needs-input Session=$1 >/dev/null
  printf '{"type":"assistant","uuid":"u-%s","message":{"content":[{"type":"text","text":"Status: needs input\\nQuestion: %s"}]}}\n' $1 "$2" > ~/.claude/projects/q/$1-0000.jsonl
  agents "$(sess $1 done idle app-20260101-0000-q-L1 $APP)"
}
qhook() { echo "{\"cwd\":\"$HOME/uhome\"}" | bash $P/scripts/hooks/questions.sh; }
ask eeee0001 "First one?"
check "tokens: negative: a NEW question is always shown" "qhook > $E2T/h && grep -q 'NEW from app' $E2T/h && grep -q 'First one?' $E2T/h"
check "tokens: nothing new, nothing printed" "qhook > $E2T/h; test ! -s $E2T/h"
check "tokens: questions and status still show it" "$U questions | grep -q 'First one?' && $U status | grep -q 'needs-input'"
ask eeee0002 "Second one?"
check "tokens: the next new question is shown" "qhook | grep -q 'Second one?'"
rm -f ~/stub/agents.json; $U reg set app Status=idle Session=- >/dev/null

# 7. report --tokens
L=$HOME/.claude/projects/tok; mkdir -p $L/s1/subagents
python3 - "$L" "$HOME/uhome" <<'PY'
import json, sys
L, home = sys.argv[1:]
def req(i, model, day="2026-12-20", **u):
    return {"type": "assistant", "timestamp": day + "T10:00:00Z", "cwd": "/x", "message": {"id": i, "model": model,
            "usage": u, "content": [{"type": "text", "text": "SECRET-MESSAGE-TEXT"}]}}
def write(f, rows):
    open(f, "w").write("".join(json.dumps(r) + "\n" for r in rows))
M = 1_000_000
a = req("m1", "claude-sonnet-5-6", input_tokens=M, output_tokens=M, cache_read_input_tokens=M,
        cache_creation_input_tokens=M, cache_creation={"ephemeral_1h_input_tokens": M})          # 2+10+0.1+4
write(L + "/s1.jsonl", [{"type": "agent-name", "agentName": "app-20260101-0000-t-L2"}, a, a])
write(L + "/s1/subagents/agent-x.jsonl", [req("m2", "claude-sonnet-5-6", output_tokens=M)])      # 10
o = req("m3", "claude-opus-5-6", day="2026-12-01", output_tokens=M); o["cwd"] = home             # 20
write(L + "/s2.jsonl", [o, dict(req("m4", "claude-nova-9", output_tokens=M), cwd=home)])
write(L + "/s3.jsonl", [req("m5", "claude-opus-5-6", output_tokens=M)])                            # not unigent's
write(L + "/s4.jsonl", [{"type": "agent-name", "agentName": "app-20260101-0000-r-L1"}, a])         # a copy of m1
import os, time
os.utime(L + "/s4.jsonl", (time.time() + 60,) * 2)
PY
check "tokens: report prices each role from the counters" "$U report --tokens > $E2T/t && grep -qE '^L2 +1 +1 .*\\\$16.10' $E2T/t && grep -qE '^L2 subagents .*\\\$10.00' $E2T/t && grep -qE '^orchestrator .*\\\$20.00' $E2T/t && grep -qF 'Total \$46.10' $E2T/t"
check "tokens: report names its price source and date" "grep -qF 'platform.claude.com/docs/en/about-claude/pricing, 2026-12-28' $E2T/t"
check "tokens: negative: an unknown model is unpriced, not guessed" "grep -q '^Unpriced.*claude-nova-9 1.0M' $E2T/t"
check "tokens: negative: no message text, no other sessions, no double count" "! grep -q 'SECRET-MESSAGE' $E2T/t && ! grep -q '^L1' $E2T/t"
check "tokens: report --since" "$U report --since 2026-12-10 --tokens > $E2T/t && grep -qF 'Total \$26.10' $E2T/t && ! $U report --tokens --since soon"

done_part
