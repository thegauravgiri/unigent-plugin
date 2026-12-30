#!/usr/bin/env bash
# Part of tests/e2e.sh; run it through that: bash tests/e2e.sh 80-records-proof
. "$(dirname "$0")/common.sh"
# the state the first part's checks build, made here without counting them
"$U" setup ~/uhome --roots ~/dev >/dev/null
"$U" onboard app ~/dev/app >/dev/null; "$U" onboard bare ~/dev/bare >/dev/null; "$U" onboard ws-backend ~/dev/ws/backend >/dev/null
cp $P/templates/task-brief.md ~/uhome/briefs/x.md
printf '# brief\nGoal: setup test\nHelper: none\nLive change: no\n' > ~/uhome/briefs/s.md
# Records local (`reg set <project> Records local`): task records never reach the project's history
rm -f ~/stub/agents.json ~/stub/next-id; echo 99 > ~/uhome/daily-cap; echo green > ~/uhome/usage-mode
mkdir -p ~/dev/loc && (cd ~/dev/loc && git init -q && echo "# loc" > CLAUDE.md && echo .claude/ > .gitignore && git add -A && git commit -qm init)
LC=$HOME/dev/loc; trust $LC; $U onboard loc $LC >/dev/null; printf '# mine\nscratch/' >> $LC/.git/info/exclude
lgo() { $U reg set loc Status=idle Session=- >/dev/null; rm -f ~/stub/bg-args; $U dispatch loc L1 ~/uhome/briefs/s.md --slug "$1"; }
ltid() { $U reg get loc 'Task ID'; }
check "records: commit by default, odd values refused" "test \"\$($U reg get loc Records)\" = commit && ! $U reg set loc Records nowhere && test \"\$($U reg get loc Records)\" = commit"
check "records: commit mode tells the session to commit its folder" "lgo r-one && grep -q 'Commit that folder together with your changes' ~/stub/bg-args && grep -q 'copy the brief file(s)' ~/stub/bg-args && ! grep -q 'Records are local' ~/stub/bg-args && ! grep -q -- '--records-local' ~/stub/bg-args && ! grep -qx '.agent/' $LC/.git/info/exclude"
check "records: local is set outside the registry table" "$U reg set loc Records local && $U reg get loc | grep -qx 'Records=local' && ! grep -q ' local ' ~/uhome/registry.md"
check "records: dry-run says so and writes nothing" "$U reg set loc Status=idle Session=- && $U dispatch loc L1 ~/uhome/briefs/s.md --dry-run | grep -q 'records: local' && ! grep -qx '.agent/' $LC/.git/info/exclude"
check "records: local prompt commits no records, excludes .agent/ in the clone only" "lgo r-two && grep -q 'Records are local for this project' ~/stub/bg-args && grep -q 'change ignore or lint config' ~/stub/bg-args && ! grep -q 'Commit that folder' ~/stub/bg-args && ! grep -q 'copy the brief file' ~/stub/bg-args && grep -q -- '--records-local' ~/stub/bg-args && grep -qx '.agent/' $LC/.git/info/exclude && grep -qx 'scratch/' $LC/.git/info/exclude && test \"\$(cat $LC/.gitignore)\" = .claude/"
LID=$(ltid); LW=$LC/.claude/worktrees/$LID; LH=$($U home loc)
(cd $LW && echo first > first && git add first && git commit -qm first)   # unmerged, so status leaves the worktree
mkdir -p $LW/.agent/tasks/$LID/scripts; printf 'Status: done\nSummary: kept local\n' > $LW/.agent/tasks/$LID/result.md; echo p > $LW/.agent/tasks/$LID/plan.md
echo 'echo hi' > $LW/.agent/tasks/$LID/scripts/run.sh; echo stale > $LW/.agent/tasks/$LID/brief.md
check "records: the worktree stays clean for git" "test -z \"\$(git -C $LW status --porcelain)\""
check "records: status collects the whole folder into the task home" "$U status >/dev/null && test \"\$($U reg get loc Status)\" = idle && test \"\$($U reg get loc 'Last task')\" = 'kept local' && test -f $LH/plan.md && test -f $LH/scripts/run.sh && ! grep -q stale $LH/brief.md"
lg() { echo "{\"cwd\":\"$LW\",\"tool_input\":{\"command\":\"$1\"}}" | bash $P/scripts/hooks/guard.sh ${2---records-local}; }
echo work > $LW/work.txt
check "records: guard allows the work itself" "! (lg 'git add -A' | grep -q deny) && ! (lg 'git add work.txt && git commit -m work' | grep -q deny)"
check "negative: records: guard refuses adding a record" "lg 'git add -f .agent/tasks/$LID/plan.md' | grep -q 'out of git' && lg 'git -C $LW add -f .' '--records-local' | grep -q deny"
git -C $LW add -f .agent/tasks/$LID/plan.md
check "negative: records: guard refuses a commit with a staged .agent/ file" "lg 'git commit -m x' | grep -q deny && lg 'cd . && git commit -am x' | grep -q deny"
check "records: without the flag the guard allows it" "! (lg 'git commit -m x' '' | grep -q deny)"
git -C $LW commit -qm tracked; echo more >> $LW/.agent/tasks/$LID/plan.md
check "negative: records: a tracked record is not committed again" "lg 'git commit -am x' | grep -q deny && lg 'git add -u' | grep -q deny && ! (lg 'git commit -m x' | grep -q deny)"
git -C $LW rm -qf --cached .agent/tasks/$LID/plan.md
check "records: removing records from git stays allowed" "! (lg 'git commit -m cleanup' | grep -q deny)"
git -C $LW commit -qm untracked; git -C $LW add work.txt; git -C $LW commit -qm work; git -C $LC merge -q --no-ff -m merged worktree-$LID
rm -f ~/stub/rm.log; agents "$(sess cccc0a0a done "" loc-$LID-L1 $LW)"
check "records: cleanup removes the finished session" "$U cleanup loc > $E2T/sc; grep -qx cccc0a0a ~/stub/rm.log"
rm -f ~/stub/agents.json; mkdir -p $LW/.agent/tasks/$LID; echo late > $LW/.agent/tasks/$LID/late-note.md   # not collected yet
check "records: cleanup collects the records before it removes the merged worktree" "$U cleanup loc > $E2T/sc; test ! -d $LW && test -f $LH/result.md && test -f $LH/scripts/run.sh && grep -qx late $LH/late-note.md"
rm -f ~/stub/agents.json
check "records: shared working branch in local mode" "$U reg set loc Work team/loc && lgo r-three && grep -q 'one shared working branch, team/loc' ~/stub/bg-args && grep -q 'Records are local' ~/stub/bg-args && ! grep -q 'Commit that folder' ~/stub/bg-args"
$U reg set loc Work - >/dev/null
check "records: back on commit, only unigent's exclude entry goes" "$U reg set loc Records commit && test \"\$($U reg get loc Records)\" = commit && lgo r-four && grep -q 'Commit that folder' ~/stub/bg-args && ! grep -q -- '--records-local' ~/stub/bg-args && ! grep -qx '.agent/' $LC/.git/info/exclude && ! grep -q 'Records local' $LC/.git/info/exclude && grep -qx 'scratch/' $LC/.git/info/exclude"
check "records: docs and orchestrator rules describe the setting" "grep -q 'Records local' $P/templates/orchestrator.md && grep -q 'Records local' $P/docs/spec.md"
$U reg set loc Status=idle Session=- >/dev/null; rm -f ~/uhome/daily-cap ~/stub/bg-args ~/stub/rm.log

# ---- proof of output ----
export UNIGENT_CHROME=""   # the PDF step is tested with a stub; a real browser is never started
XS=$HOME/proofstub; mkdir -p $XS; XA=$HOME/dev/prf; XB=$HOME/dev/prf-origin.git
cat > $XS/host.py <<'PY'
import json,os,sys
D=os.path.expanduser("~/proofstub"); name=sys.argv[1]; a=sys.argv[2:]
open(D+"/calls","a").write(name+" "+" ".join(a)+"\n")
def load():
    try: return json.load(open(D+"/comments.json"))
    except OSError: return []
def save(c): json.dump(c,open(D+"/comments.json","w"))
def flag(f): return os.path.exists(D+"/"+f)
def val(k): return a[a.index(k)+1] if k in a else ""
line=" ".join(a)
if name=="gh":
    pr='[{"number":7,"url":"https://h.example/o/r/pull/7","mergeable":"MERGEABLE"}]'
    if a[:2]==["pr","list"]: print(pr if flag("open") else "[]")
    elif a[:2]==["pr","create"]: open(D+"/open","w"); print("https://h.example/o/r/pull/7")
    elif "--help" in a: print("--attach file")
    elif a[:2]==["pr","comment"]:
        body=open(val("--body-file")).read(); files=[a[i+1] for i,x in enumerate(a) if x=="--attach"]
        if files and flag("upload-fails"): sys.exit("upload failed")
        for f in files:
            assert os.path.isfile(f); body=body.replace("]("+f+")","](https://files.example/"+f[2:]+")")
        c=load(); c.append({"id":len(c)+100+sum(1 for _ in open(D+"/calls")),"body":body,"user":"me"}); save(c)
    elif a[0]=="api":
        if "DELETE" in a: save([c for c in load() if str(c["id"])!=a[-1].rsplit("/",1)[-1]])
        elif "user" in a: print("me")
        elif ".private" in a: print("false" if flag("public") else "true")
        else:
            for c in load(): print(json.dumps(c))
else:
    pr='[{"pullRequestId":12,"url":"https://api.example/pr/12","mergeStatus":"succeeded"}]'
    if a[:3]==["repos","pr","list"]: print(pr if flag("open") else "[]")
    elif a[:3]==["repos","pr","create"]: open(D+"/open","w"); print("{}")
    elif a[:3]==["devops","project","show"]: print("private")
    elif a[:2]==["account","get-access-token"]: print("")
    elif a[:2]==["devops","invoke"]:
        t=load()
        if val("--http-method")=="POST":
            b=json.load(open(val("--in-file"))); b["id"]=len(t)+1; b["comments"][0]["id"]=1; t.append(b); save(t)
        print(json.dumps({"value":t}))
PY
for n in gh az; do printf '#!/usr/bin/env bash\nexec python3 -I "$HOME/proofstub/host.py" %s "$@"\n' $n > $XS/$n; chmod +x $XS/$n; done
cat > $XS/chrome <<'S'
#!/usr/bin/env bash
for a in "$@"; do case $a in --print-to-pdf=*) out=${a#*=} ;; file://*) cp "${a#file://}" "$HOME/proofstub/page.html" ;; esac; done
printf '%%PDF-1.4 stub' > "$out"
S
chmod +x $XS/chrome
git init -q --bare $XB; git clone -q $XB $XA 2>/dev/null
( cd $XA && echo "# prf" > CLAUDE.md && git add -A && git commit -qm init && git branch -M main && git push -q -u origin main )
python3 - <<'PY'
import json,os
h=os.path.expanduser("~"); f=f"{h}/.claude.json"; d=json.load(open(f)); d["projects"][f"{h}/dev/prf"]={"hasTrustDialogAccepted":True}
json.dump(d,open(f,"w"))
PY
UNIGENT_NONINTERACTIVE=1 $U onboard prf $XA >/dev/null 2>&1 </dev/null; $U reg set prf Base main >/dev/null
echo 99 > ~/uhome/daily-cap; echo green > ~/uhome/usage-mode; rm -f ~/stub/agents.json ~/stub/agents-all.json ~/.config/unigent/usage.json
mkpng() { python3 - "$1" "$2" <<'PY'
import struct,sys,zlib
def chunk(t,d): return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d))
w,h,v=64,40,int(sys.argv[2])
raw=b"".join(b"\0"+bytes([v,100,150])*w for _ in range(h))
open(sys.argv[1],"wb").write(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b""))
PY
}
xbranch() { ( cd $XA && git checkout -q -b $1 main && echo "$1" > n.txt && git add -A && git commit -qm "change $1" && git checkout -q main ); }
xtask() { # xtask <task id> <branch>: a finished task of prf on that branch; prints its folder
  local h=$XA/.git/unigent/tasks/$1; mkdir -p $h
  echo "$2" > $h/branch.txt
  printf 'Status: done\nSummary: Change the page.\nEvidence: ok\nBranch: %s\nVerify: run the app and open http://localhost:3000 - the new form\nNext step: review\n' "$2" > $h/result.md
  $U reg set prf "Task ID=$1" Status=idle >/dev/null; echo $h; }
xproof() { # xproof <task folder> <branch>: two screenshots and a manifest captured at the branch tip
  mkdir -p $1/proof; mkpng $1/proof/01-form.png 10; mkpng $1/proof/02-saved.png 200
  printf '{"sha":"%s","files":[{"file":"01-form.png","kind":"image","caption":"The new form <img src=x>"},{"file":"02-saved.png","kind":"image","caption":"Saved"}]}' "$(git -C $XA rev-parse $2)" > $1/proof/manifest.json; }
xurl() { git -C $XA remote set-url origin "$1"; git -C $XA config remote.origin.pushurl $XB; rm -f $XS/calls $XS/open $XS/comments.json $XS/public $XS/upload-fails; : > $XS/calls; }
xpr() { PATH=$XS:$PATH $U pr prf "$@"; }
ncom() { python3 -c 'import json,os;print(len(json.load(open(os.path.expanduser("~/proofstub/comments.json")))) if os.path.exists(os.path.expanduser("~/proofstub/comments.json")) else 0)'; }

xbranch feature/backend; BH=$(xtask 20260401-0000-backend feature/backend)
xurl git@github.com:o/r.git
check "proof: negative: a backend-only task (no capture) gets no comment and no upload" "xpr feature/backend > $E2T/x 2>&1 && ! grep -q 'screenshots' $E2T/x && ! grep -q 'gh pr comment\|gh api' $XS/calls && test \"\$(ncom)\" = 0"

xbranch feature/ui; XT=$(xtask 20260402-0000-ui feature/ui); xproof $XT feature/ui
check "proof: build makes the PDF, with captions escaped" "UNIGENT_CHROME=$XS/chrome $U proof build $XT/proof > $E2T/x && test -s $XT/proof/screenshots.pdf && grep -q '&lt;img src=x&gt;' $XS/page.html && ! grep -q '<img src=x>' $XS/page.html && grep -q 'data:image/png;base64' $XS/page.html"
if command -v ffmpeg >/dev/null 2>&1; then
check "proof: build makes a slideshow GIF of the screenshots" "$U proof build $XT/proof >/dev/null && head -c 6 $XT/proof/screenshots.gif | grep -q GIF89a"
check "proof: a recording becomes a GIF of its own" "mkdir -p $XS/v && ffmpeg -loglevel error -y -f lavfi -i testsrc=size=320x200:rate=5 -t 2 $XS/v/demo.webm && printf '{\"sha\":\"abcdef1\",\"files\":[{\"file\":\"demo.webm\",\"kind\":\"video\",\"caption\":\"flow\"}]}' > $XS/v/manifest.json && $U proof build $XS/v >/dev/null && test -s $XS/v/demo.gif && test ! -e $XS/v/screenshots.gif"
else ok "proof: GIF checks (skipped: no ffmpeg here)"; fi
check "proof: with no browser and no ffmpeg it says so and succeeds" "mkdir -p $XS/nf && for t in bash sh dirname git python3 uname; do ln -sf \"\$(command -v \$t)\" $XS/nf/\$t; done; PATH=$XS/nf $U proof build $XT/proof > $E2T/x 2>&1; grep -q 'no PDF' $E2T/x && grep -q 'no GIF' $E2T/x"
bad_manifest() { rm -rf $XS/bad; mkdir -p $XS/bad; mkpng $XS/bad/a.png 1; mkpng $XS/outside.png 2; ln -sf $XS/outside.png $XS/bad/link.png; echo "not a png" > $XS/bad/fake.png
  printf '{"sha":"abcdef1","files":[{"file":"%s","kind":"%s"}]}' "$1" "${2:-image}" > $XS/bad/manifest.json; ! $U proof build $XS/bad > $E2T/x 2>&1; }
check "proof: a path outside the folder is refused" "bad_manifest ../outside.png && grep -q refused $E2T/x"
check "proof: a symlink is refused"                  "bad_manifest link.png && grep -q refused $E2T/x"
check "proof: a file that is not what it says is refused" "bad_manifest fake.png && grep -q 'not a image\|is not a' $E2T/x"
check "proof: an unknown kind is refused"            "bad_manifest a.png archive"

check "proof: dry run lists the files and the local PDF and calls no host" "xurl git@github.com:o/r.git; UNIGENT_CHROME=$XS/chrome xpr feature/ui --dry-run > $E2T/x 2>&1; grep -q 'upload .*\.\(gif\|png\)' $E2T/x && grep -q 'local only, never uploaded: .*screenshots.pdf' $E2T/x && test ! -s $XS/calls"
check "proof: pr posts one comment with the images and Verify, never the PDF" "xurl git@github.com:o/r.git; UNIGENT_CHROME=$XS/chrome xpr feature/ui > $E2T/x 2>&1; test \"\$(ncom)\" = 1 && grep -q 'Screenshots for review' $XS/comments.json && grep -q 'files.example' $XS/comments.json && grep -q 'Verify: run the app' $XS/comments.json && ! grep -q 'attach.*pdf' $XS/calls"
check "proof: running pr again adds no second comment" "xpr feature/ui > $E2T/x 2>&1; grep -q 'already up to date' $E2T/x && test \"\$(ncom)\" = 1"
python3 - <<'PY'
import json,os
p=os.path.expanduser("~/proofstub/comments.json"); c=json.load(open(p)); c.append({"id":1,"body":"a reviewer <!-- unigent-proof:v1 000000000000 full -->","user":"someone"}); json.dump(c,open(p,"w"))
PY
check "proof: a later code commit marks the capture as old, replacing only our own comment" "( cd $XA && git checkout -q feature/ui && echo more >> n.txt && git commit -qam more && git checkout -q main ); xpr feature/ui > $E2T/x 2>&1; test \"\$(ncom)\" = 2 && grep -q 'older than the branch tip (1 later commit)' $XS/comments.json && grep -q 'a reviewer' $XS/comments.json"
check "proof: --no-proof posts nothing"  "xurl git@github.com:o/r.git; xpr feature/ui --no-proof >/dev/null 2>&1; test \"\$(ncom)\" = 0"
check "proof: a public repository gets names only" "xurl git@github.com:o/r.git; : > $XS/public; xpr feature/ui > $E2T/x 2>&1; test \"\$(ncom)\" = 1 && ! grep -q -- '--attach \./' $XS/calls && ! grep -q 'files.example' $XS/comments.json && grep -q '01-form.png' $XS/comments.json"
check "proof: a public repository gets the files when the brief asks by name" "xurl git@github.com:o/r.git; : > $XS/public; echo 'Proof: screenshots' > $XT/brief.md; xpr feature/ui >/dev/null 2>&1; rm $XT/brief.md; grep -q 'files.example' $XS/comments.json"
check "proof: a failed upload leaves a list of names, no local path, and pr still succeeds" "xurl git@github.com:o/r.git; : > $XS/upload-fails; xpr feature/ui > $E2T/x 2>&1 && test \"\$(ncom)\" = 1 && grep -q '01-form.png' $XS/comments.json && ! grep -q '$HOME' $XS/comments.json && grep -q 'files not uploaded' $E2T/x"
check "proof: GitHub Enterprise gets the list, not an attach" "xurl git@github.acme.invalid:o/r.git; xpr feature/ui >/dev/null 2>&1; test \"\$(ncom)\" = 1 && ! grep -q -- '--attach \./' $XS/calls"
check "proof: Azure DevOps with no token posts the list through az devops invoke" "xurl git@ssh.dev.azure.com:v3/org/proj/repo; xpr feature/ui > $E2T/x 2>&1; test \"\$(ncom)\" = 1 && grep -q 'pullRequestThreads' $XS/calls && grep -q '01-form.png' $XS/comments.json && grep -q 'unigent.proof' $XS/comments.json && grep -q 'files not uploaded' $E2T/x"
cat > $XS/az.py <<'PY'
import io,json,os,sys,tempfile,urllib.error
sys.path[:0]=[sys.argv[1]+"/scripts", sys.argv[1]+"/scripts/hooks"]
import proof
os.environ["AZURE_DEVOPS_EXT_PAT"]="placeholder"
seen=[]
class O:
    def __init__(s,*h): assert proof.NoRedirect in h
    def open(s,req,timeout):
        seen.append((req.get_method(),req.full_url,req.headers.get("Authorization","")))
        if req.get_method()=="POST" and "dup" in req.full_url: raise urllib.error.HTTPError(req.full_url,409,"exists",{},None)
        if req.get_method()=="POST": return io.BytesIO(json.dumps({"url":"https://a.example/1"}).encode())
        return io.BytesIO(json.dumps({"value":[{"displayName":seen[-2][1].split("/")[-1].split("?")[0],"url":"https://a.example/old"}]}).encode())
proof.urllib.request.build_opener=O
h=proof.Azure(".","https://dev.azure.com/org/My%20Proj/_git/repo","12")
d=tempfile.mkdtemp()
for n in ("new.png","dup.png"): open(os.path.join(d,n),"wb").write(b"x")
out=h.upload([(os.path.join(d,"new.png"),"a"),(os.path.join(d,"dup.png"),"b")],d)
assert [u for u,_ in out]==["https://a.example/1","https://a.example/old"], out
assert seen[0][1].startswith("https://dev.azure.com/org/My%20Proj/_apis/git/repositories/repo/pullRequests/12/attachments/new-"), seen[0][1]
assert seen[0][2].startswith("Basic ")
PY
check "proof: Azure upload: content-hashed name, PAT header, no redirects, an existing name is reused" "python3 -I $XS/az.py $P"
check "proof: preview link pattern is validated and printed" "! $U reg set prf Preview 'ftp://x' && $U reg set prf Preview 'https://pr-{pr}.example.net/{branch}' && xurl git@github.com:o/r.git && xpr feature/ui > $E2T/x 2>&1 && grep -qx 'preview: https://pr-7.example.net/feature-ui' $E2T/x && $U reg set prf Preview -"
check "proof: Verify is its own section, not part of the question" "printf 'Status: needs input\nBranch: b\nVerify: run it\nQuestion: which?\nNext step: x\n' > $E2T/v && python3 -c 'import sys;sys.path[:0]=[\"$P/scripts\"];import pr;s=pr.sections(open(\"$E2T/v\").read());assert s[\"verify\"]==\"run it\" and s[\"branch\"]==\"b\" and s[\"question\"]==\"which?\"'"

# dispatch: the prompt, the brief line, the home switch, git and the hooks
xb() { printf 'Goal: proof %s\nHelper: none\nLive change: no\n%s\n' "$1" "$2" > ~/uhome/briefs/pf.md; }
xgo() { $U reg set prf Status=idle Session=- "Task ID=-" >/dev/null; rm -f ~/stub/bg-args; $U dispatch prf ${XL:-L1} ~/uhome/briefs/pf.md --slug "$1" > $E2T/x 2>&1; }
check "proof: default prompt asks for a capture, and nothing for backend-only work" "xb a ''; xgo pfa && grep -q 'Proof of output' ~/stub/bg-args && grep -q 'Backend-only, docs, config' ~/stub/bg-args && grep -q 'at most 6 screenshots' ~/stub/bg-args"
check "proof: the capture folder is excluded in the clone" "grep -qxF '**/.agent/tasks/*/proof/' $XA/.git/info/exclude && test \"\$(grep -cF 'tasks/*/proof' $XA/.git/info/exclude)\" = 1"
check "proof: Checks light lowers the budget" "xb b 'Checks: light'; xgo pfb && grep -q 'at most 3 screenshots' ~/stub/bg-args && grep -q 'no recording' ~/stub/bg-args"
check "proof: Proof: none puts no capture rule in the prompt" "xb c 'Proof: none'; xgo pfc && ! grep -q 'Proof of output' ~/stub/bg-args"
check "proof: home off beats a brief that asks" "echo off > ~/uhome/proof; xb d 'Proof: video'; xgo pfd; r=\$?; rm ~/uhome/proof; test \$r = 0 && ! grep -q 'Proof of output' ~/stub/bg-args"
check "proof: L0 captures nothing by itself, and does when asked" "xb e ''; XL=L0 xgo pfe && ! grep -q 'Proof of output' ~/stub/bg-args && xb f 'Proof: screenshots' && XL=L0 xgo pff && grep -q 'Proof of output' ~/stub/bg-args"
check "proof: a bad Proof value is refused, the template line means auto" "xb g 'Proof: always'; ! xgo pfg && grep -q 'use auto' $E2T/x && cp $P/templates/task-brief.md ~/uhome/briefs/pf.md && $U dispatch prf L1 ~/uhome/briefs/pf.md --dry-run | grep -q 'proof: auto'"
XW=$XA/.claude/worktrees/pw; git -C $XA worktree add -q -b feature/pw $XW main
XID=20260403-0000-pw; XD=$XW/.agent/tasks/$XID; mkdir -p $XD/proof; mkpng $XD/proof/a.png 5; echo '{"files":[]}' > $XD/proof/manifest.json; echo 'Status: done' > $XD/result.md; ln -s /etc/hosts $XD/proof/l.txt
check "proof: capture files do not show in git status, and git add takes none" "test -z \"\$(git -C $XW status --porcelain -- $XD/proof)\" && git -C $XW add -A && test -z \"\$(git -C $XW diff --cached --name-only | grep proof/)\""
gd() { echo "{\"cwd\":\"$XW\",\"tool_input\":{\"command\":\"$1\"}}" | bash $P/scripts/hooks/guard.sh | grep -q deny; }
check "proof: guard refuses a forced add and a commit of a capture file" "gd 'git add -f .agent/tasks/$XID/proof/a.png' && git -C $XW add -f .agent/tasks/$XID/proof/a.png && gd 'git commit -m x'; r=\$?; git -C $XW reset -q; test \$r = 0"
check "proof: guard leaves an ordinary add alone" "! gd 'git add -A'"
$U reg set prf "Task ID=$XID" Status=idle >/dev/null
check "proof: capture files are collected to the task folder, symlinks are not" "$U sync prf && test -f $XA/.git/unigent/tasks/$XID/proof/a.png && test ! -e $XA/.git/unigent/tasks/$XID/proof/l.txt"
rm -f $XA/.git/unigent/tasks/$XID/proof/a.png
check "proof: cleanup collects them again before a worktree can go" "$U cleanup prf > $E2T/x 2>&1; test -f $XA/.git/unigent/tasks/$XID/proof/a.png"
rm -f ~/uhome/daily-cap ~/stub/bg-args; unset UNIGENT_CHROME

# ---- CLAUDE.local.md as a project's rules (local-guide) ----
LG=~/dev/lguide; mkdir -p $LG && ( cd $LG && git init -q && echo x > f && git add -A && git commit -qm init && echo "# local rules" > CLAUDE.local.md )
NG=~/dev/noguide; mkdir -p $NG && ( cd $NG && git init -q && echo x > f && git add -A && git commit -qm init )
trust() { python3 -c 'import json,os,sys;f=os.path.expanduser("~/.claude.json");d=json.load(open(f));d["projects"][os.path.realpath(sys.argv[1])]={"hasTrustDialogAccepted":True};d["projects"][sys.argv[1]]={"hasTrustDialogAccepted":True};json.dump(d,open(f,"w"))' "$1"; }
trust $LG; trust $NG; echo '[]' > ~/stub/agents.json; rm -f ~/uhome/daily-cap; echo 99 > ~/uhome/daily-cap; printf 'Goal: lg\n' > ~/uhome/briefs/lg.md
check "local guide: discover shows rules for CLAUDE.local.md only" "$U discover --all --json | python3 -c 'import json,sys;r={x[\"path\"].rsplit(\"/\",1)[1]:x[\"rules\"] for x in json.load(sys.stdin)};assert r[\"lguide\"] is True and r[\"noguide\"] is False'"
check "local guide: onboard registers it ready, activate accepts it" "$U onboard lguide $LG && $U reg get lguide Status | grep -q idle && $U reg set lguide Status=dormant && $U onboard --activate lguide && $U reg get lguide Status | grep -q idle"
check "local guide: none is still refused (activate and dispatch)" "$U onboard noguide $NG && $U reg get noguide Status | grep -q dormant && ! $U onboard --activate noguide && ! $U dispatch noguide L1 ~/uhome/briefs/lg.md && $U reg set noguide Status=idle && ! $U dispatch noguide L1 ~/uhome/briefs/lg.md --dry-run > $E2T/x 2>&1 && grep -q 'no CLAUDE.md, AGENTS.md or CLAUDE.local.md' $E2T/x"
check "local guide: a group import alone is not rules" "echo '@/x/home/groups/c/CLAUDE.md' > $NG/CLAUDE.local.md && ! $U onboard --activate noguide; r=\$?; rm $NG/CLAUDE.local.md; test \$r = 0"
check "local guide: dispatch names the file and hides it from git" "rm -f ~/stub/bg-args; $U dispatch lguide L1 ~/uhome/briefs/lg.md && grep -q \"rules in .*lguide/CLAUDE.local.md\" ~/stub/bg-args && test -z \"\$(git -C $LG status --porcelain -- CLAUDE.local.md)\""
check "local guide: the task worktree sits under the file and does not carry it" "w=\$(cat \$($U home lguide)/worktree.txt); case \$w/ in */dev/lguide/.claude/worktrees/*) ;; *) false ;; esac && test -d \$w && test ! -e \$w/CLAUDE.local.md"
# bootstrap: --local by flag, automatic with Records local, never committed
BL=~/dev/lboot; mkdir -p $BL && ( cd $BL && git init -q && echo x > f && git add -A && git commit -qm init ); trust $BL
$U onboard lboot $BL >/dev/null
check "local guide: --local needs --bootstrap" "! $U dispatch lguide L1 ~/uhome/briefs/lg.md --local --dry-run"
check "local guide: bootstrap --local asks for CLAUDE.local.md, plain bootstrap does not" "$U dispatch lboot L1 - --bootstrap --local --dry-run | grep -q 'guide: CLAUDE.local.md' && ! $U dispatch lboot L1 - --bootstrap --dry-run | grep -q 'guide:'"
check "local guide: Records local bootstraps locally by itself" "$U reg set lboot Records local && $U dispatch lboot L1 - --bootstrap && grep -q 'Local guide: write CLAUDE.local.md' ~/stub/bg-args && grep -q 'CLAUDE.local.md exists' \$($U home lboot)/brief.md"
BW=$(cat $($U home lboot)/worktree.txt); BID=$($U reg get lboot "Task ID"); mkdir -p $BW/.agent/tasks/$BID
echo '# drafted' > $BW/CLAUDE.local.md; echo 'Status: done' > $BW/.agent/tasks/$BID/result.md
check "local guide: the session's file is never committable" "test -z \"\$(git -C $BW status --porcelain)\""
check "local guide: it reaches the project root, project stays dormant" "echo '{\"cwd\":\"$BL\",\"session_id\":\"deadbeef-1\",\"last_assistant_message\":\"Status: done\\nSummary: g\",\"hook_event_name\":\"Stop\"}' | bash $P/scripts/hooks/log-turn.sh; grep -qx '# drafted' $BL/CLAUDE.local.md && $U reg get lboot Status | grep -q dormant && test -z \"\$(git -C $BL status --porcelain -- CLAUDE.local.md)\""
check "local guide: a follow-up updates it, the owner's edit is kept" "sleep 1; echo '# v2' > $BW/CLAUDE.local.md && $U sync lboot && grep -qx '# v2' $BL/CLAUDE.local.md && echo '# owner' > $BL/CLAUDE.local.md && sleep 1 && echo '# v3' > $BW/CLAUDE.local.md && $U sync lboot && grep -qx '# owner' $BL/CLAUDE.local.md"
check "local guide: status keeps it dormant, and the file outlives the worktree" "$U status >/dev/null && $U cleanup lboot >/dev/null && $U reg get lboot Status | grep -q dormant && grep -qx '# owner' $BL/CLAUDE.local.md"
check "local guide: activate makes it idle and status keeps it so" "$U onboard --activate lboot && $U status >/dev/null && $U reg get lboot Status | grep -q idle"
# a workspace folder's CLAUDE.local.md counts for its repos, as CLAUDE.md does
mkdir -p ~/dev/lws/api && echo '# ws local' > ~/dev/lws/CLAUDE.local.md && (cd ~/dev/lws/api && git init -q && echo x > f && git add -A && git commit -qm init); trust ~/dev/lws/api
check "local guide: a workspace CLAUDE.local.md counts" "$U onboard lws-api ~/dev/lws/api && $U reg get lws-api Status | grep -q idle && $U dispatch lws-api L1 ~/uhome/briefs/lg.md && grep -q 'rules in .*lws/CLAUDE.local.md' ~/stub/bg-args"
rm -f ~/uhome/daily-cap ~/stub/bg-args
done_part
