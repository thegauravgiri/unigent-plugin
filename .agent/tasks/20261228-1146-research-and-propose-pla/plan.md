# Plan: proposal only (docs/proposals/proof-of-output.md). No code changes.

## Outline of the proposal
1. Research with sources; corrections to the brief (gh >= 2.99 has --attach; `az devops invoke --in-file` cannot send binary).
2. When proof applies: brief `Proof: auto|screenshots|video|none` (absent = auto), home file `proof` = off.
   Order: brief none > home off (beats every other brief value) > brief screenshots|video > auto.
   auto = session judges from the diff: visible UI, generated document/video, CLI text users read. Backend, docs, config,
   tests, refactor: none, so no folder, no manifest, no comment (decided in code by the missing manifest).
3. Capture: once, at the end, after checks. auto/full: <=6 screenshots 1440x900 + <=1 recording <=30 s (only for motion or a
   multi-step interaction). light: <=3 screenshots, no recording unless Proof: video. L0: only when forced.
   5-minute wall cap, one retry, never blocks a result. Only tools the project/machine already has; no installs.
   CLI output goes as a text block (no image tokens). Stand-in data only. Session reviews one contact sheet.
4. Storage: .agent/tasks/<id>/proof/ with its own .gitignore containing `*` (never committed, both Records modes);
   manifest.json {sha, verify, files[{file,kind,caption}]}. hook.py sync_task copies proof/ to the task home also in
   commit mode (today only TASK_FILES). cleanup removes worktrees, so sync comes first.
5. Upload (`unigent pr`, new scripts/proof.py): only when the task's branch.txt equals the PR branch and a manifest
   exists; runs for a new PR and for an already open one. Validation: plain file names inside proof/, no symlinks,
   extension + magic bytes, size caps. Dry run lists files and warns that attachments are publication.
   GitHub: gh >= 2.99 `gh pr comment --attach` (github.com only; write access). Azure: POST pull request attachments with
   stdlib urllib and a token from `az account get-access-token`, thread via the same; idempotency by thread property.
   GitLab: `glab api --method POST projects/:id/uploads --form file=@`, then an MR note.
   Idempotent by marker + content hash; on changed content post new then delete only our own marked comment.
   Fallback (GHES, old gh, no CLI, failure): comment with Verify line and file list when a comment is possible, else print
   local paths and the PR link. Never fails `unigent pr`. `--no-proof` skips.
6. `Verify:` result line after `Branch:` (preview URL or command + local URL, and what to look at); add to pr.py SECTIONS
   and the questions.py terminator; orchestrator report shows it and asks the owner to check, in the same report.
   Optional per-project preview URL pattern ({pr}, {branch}); unigent never deploys.
   Shared working branch projects get no PR from unigent: Verify line and local paths only.
7. Exact changes per file, e2e checks (incl. backend-only negative), cost estimates from measured numbers, open questions.

## Measured (this Mac, 2026-12-28; static sample page)
playwright-core 1.66.1 + system Chrome: launch+load 2.1 s, 6 shots 0.33 s, 30 s recording 31.6 s wall.
webm 2.1 MB -> mp4 0.31 MB (1.3 s), gif 960px 3.2 MB (3.6 s). Contact sheet 6 shots 960x900, 55 KB (0.07 s).
Chrome --headless --screenshot: 3.2 s cold, 0.6 s warm.
Image tokens (Anthropic vision docs, ceil(w/28)*ceil(h/28)): 1440x900 = 1716; 6 = 10296; sheet 960x900 = 1155.
Reference task 20261228-1145 (started 11:45) had no result yet; to be re-read before finishing.

## Revision after review round 1 (these override the outline above)
1. ACCEPTED. `pr` does not use `hook.py home`. proof.py scans <git common dir>/unigent/tasks/*/branch.txt for the exact PR
   branch and takes the newest task ID that has proof/manifest.json.
2. ACCEPTED. Capture runs after the last code commit and the base merge; manifest.sha = that HEAD. At upload,
   `git log --no-merges <sha>..<branch> ^<remote>/<target> -- . ':(exclude).agent'` non-empty (or sha unknown) = stale:
   the comment is headed "Captured at <sha>, older than the branch tip" with the commit count, and the dry run says so.
   A follow-up that reuses a task folder must replace or remove the manifest.
3. ACCEPTED. dispatch writes `.agent/tasks/*/proof/` into the clone's info/exclude (own marker line) in BOTH Records
   modes before the session starts; no nested .gitignore to rely on. guard.py also refuses `git add -f`/commit of proof/.
4. ACCEPTED. Azure thread list/create/update goes through `az devops invoke` (JSON bodies), so every existing az sign-in
   works for the comment. Only the binary upload uses urllib, with AZURE_DEVOPS_EXT_PAT (basic) or else the AAD token
   from `az account get-access-token`; with neither, the comment is posted without images (fallback).
5. ACCEPTED. Uploaded names carry a content hash (<stem>-<sha256[:8]>.<ext>); "already exists" = list and reuse.
Non-blocking, all accepted: {branch} only in result.md, {pr} filled by `unigent pr` into comment and output; report block
gets a Verify line (6 lines). The mandatory `pr --dry-run` shown to the owner is the look before publication (also an open
question); captions and Verify are scrubbed; comments carry file names, never local paths. cleanup.sh sync gate covers
proof in commit mode; sync_task skips symlinks. dispatch validates `Proof:` and home `proof` like `Checks:`; pr calls
proof.py with `|| note` on both the existing-PR and new-PR exits. The backend-only e2e check proves "no manifest, no
comment"; "no capture" is model judgement, said so. Estimates add app start, stand-in data and script-writing tokens,
from the reference task. glab without `--form` support: fallback comment.

## Build (owner: "build unigent", relayed 2026-12-28)
Follow docs/proposals/proof-of-output.md section 3, GIF on the comment, PDF local. Order:
1. dispatch.sh (Proof:, home `proof`, prompt rule, exclude entry), lib.sh proof_exclude, hook.py sync, cleanup.sh, guard.py.
2. scripts/proof.py (build; publish), pr.sh (--no-proof), pr.py + questions.py (Verify), reg.py (Preview), bin/unigent.
3. Templates, orchestrator rules, commands/pr.md, README, docs/spec.md, e2e checks. No CHANGELOG/version (release only).
Defaults for open questions: auto on; dry run is the look; public repo = names only unless the brief forces proof;
replace our own old comment; keep local files (no auto delete); no later `proof` command; after only. Panel skipped.
Verification: full tests/e2e.sh in a throwaway HOME, baseline first. No diff verifier (one helper per task, used).
