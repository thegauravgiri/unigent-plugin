# Proposal: proof of output for visible changes

Status: released in 0.3.6. Written 2026-12-28. The panel does not show `Verify:` yet.

The owner's answers (2026-12-28): "i like the idea, images compile into pdf and gif for comments", then "for gh and devops, we put gif, pdf is for the owner to locally review". So the pull request comment carries GIFs only, and the screenshots are compiled into one PDF that stays on the owner's machine.

When a task changes something a person can see, the session captures it once at the end and builds one PDF for the owner to review locally, `unigent pr` posts one "Screenshots for review" comment with GIFs, and the result asks the owner to check the output. A backend-only task produces no capture and no comment.

## 1. Research

### How teams review visual changes

| Practice | What it gives | Use here |
| --- | --- | --- |
| Screenshots in the pull request. Zulip asks for them on every visual change, best as matching before/after pairs ([guide](https://zulip.readthedocs.io/en/12.2/contributing/presenting-visual-changes.html)). GitLab asks for them on user-facing changes ([design contribution docs](https://docs.gitlab.com/development/contributing/design)). | A reviewer sees the change without running it. | The core of this proposal. |
| GIF or video for interactions ([Dockyard](https://dockyard.com/blog/2019/12/06/writing-digestible-pull-requests)). | Shows flows and states that stills hide. | Only when the change is about motion or a multi-step flow. |
| Preview deployments: [Vercel](https://vercel.com/docs/deployments/preview-deployments), [Netlify](https://docs.netlify.com/deploy/deploy-types/deploy-previews/), [Azure Static Web Apps](https://learn.microsoft.com/azure/static-web-apps/preview-environments) (automatic from GitHub; Azure DevOps needs named environments set up by hand). | A live link per pull request. | Link to it when the project has one. unigent never deploys. |
| Playwright [video](https://playwright.dev/docs/videos) (saved when the context closes; default size fits 800x800 unless set) and screenshots. | Scriptable, headless capture. | Use it when the project already has it. |
| Visual regression tools (Playwright `toHaveScreenshot`, Chromatic, Percy). | Pixel diffs against baselines. | Out of scope: needs baselines, CI and often a paid service. A project that has one keeps using it. |

### Attaching files to a pull request

| Host | What works | Limits |
| --- | --- | --- |
| GitHub.com | **The brief's premise is out of date.** `gh` 2.99.0 added `--attach` to `gh pr comment`, `pr create` and `pr edit` ([changelog](https://blog.github.com/changelog/2026-09-01-github-cli-media-in-issues-pull-requests-and-comments/)). The installed 2.101.0 help lists it. | Needs write access, and an OAuth or classic token. Images 10 MB; video 10 MB (free) or 100 MB (paid) ([docs](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files)). Private-repo attachments are visible only to people with access; public-repo ones to anyone. |
| GitHub Enterprise Server | `--attach` is not supported (same changelog). | Fallback comment. |
| Azure DevOps | `POST .../pullRequests/{id}/attachments/{fileName}?api-version=7.1`, body `application/octet-stream` ([REST](https://learn.microsoft.com/en-us/rest/api/azure/devops/git/pull-request-attachments/create?view=azure-devops-rest-7.1)); then a thread with markdown image links. | `az devops invoke --in-file` cannot send it: the extension runs `json.loads` on the file (read in `azext_devops/dev/team/invoke.py`, 1.0.12). `az rest --body @file` reads the file as text, which would corrupt a PNG. So the upload is a stdlib `urllib` call. |
| GitLab | `POST /projects/:id/uploads` (multipart `file`), returns ready markdown ([API](https://docs.gitlab.com/api/project_markdown_uploads/)); `glab api --form file=@path` does it ([CLI](https://docs.gitlab.com/cli/api/)). | An older `glab` without `--form` gets the fallback comment. `glab` is not installed here, so this path is untested. |

This research ran no upload itself. The reference task (section 4) ran the Azure path: 11 attachments uploaded and read back byte-identical, with the `az` account token held in memory; how they render in the web page was not viewed. The GitHub and GitLab paths are untested.

**PDF.** It is not uploaded: it is for the owner's local review. (`gh --attach` could not take it anyway: [images and video only](https://docs.github.com/en/github-cli/github-cli/attaching-files-with-github-cli).)

### Token cost of looking at images

An image costs `ceil(width/28) x ceil(height/28)` visual tokens ([Anthropic vision docs](https://platform.claude.com/docs/en/build-with-claude/vision)). Current models downscale only above 2576 px on the long edge or 4784 tokens.

| Image | Tokens |
| --- | --- |
| 640x400 | 345 |
| 1280x800 | 1,334 |
| 1440x900 | 1,716 |
| 1920x1080 | 2,691 |
| Six 1440x900 screenshots, read one by one | 10,296 |
| One contact sheet of the six (960x900) | 1,155 |

An image read early stays in the context and is paid for again on later turns. So: capture at the end, and look at **one contact sheet**. Open a single full image only if the sheet shows something wrong. Without `ffmpeg`, open at most two images. The session never "views" a video.

### Time to capture (measured on the owner's Mac, static sample page)

| Step | Time | Size |
| --- | --- | --- |
| Playwright + system Chrome: launch and load | 2.1 s | |
| 6 screenshots at 1440x900 | 0.33 s | |
| 30 s recording at 1280x720 | 31.6 s | webm 2.1 MB |
| webm to mp4 | 1.3 s | 0.31 MB |
| webm to GIF (8 fps, 960 px) | 3.6 s | 3.2 MB |
| Contact sheet (`ffmpeg tile`) | 0.07 s | 55 KB |
| PDF of 6 screenshots (headless Chrome `--print-to-pdf`) | 2.5 s | 434 KB |
| Slideshow GIF of 6 screenshots (960 px) | 0.24 s | 71 KB |
| Without Playwright: `chrome --headless --screenshot` | 3.2 s first, 0.6 s after | 79 KB |

The browser part is seconds. The real cost is starting the app, stand-in data and writing the capture script, which depend on the project.

### Screenshots or a recording

- Screenshots by default: fast, small, readable at a glance on every host.
- A recording only when stills cannot show the point: animation, drag, streaming, a flow of three or more steps, or the deliverable is itself a video.
- The comment carries GIFs, at most 5 MB each (the reference case posted 1.2 and 1.5 MB GIFs; inline playback still to be checked by eye). A recording becomes a GIF. A change with screenshots only becomes one slideshow GIF, 2 s per screenshot (our reading of "we put gif"). Without `ffmpeg` there is no GIF: the comment shows the screenshots inline and a recording stays on disk.
- Screenshots are compiled into one PDF, one captioned image per page after a cover page (commit and the list of captions). The reference task's screenshots were also compiled this way by hand: 10 pages, about 0.9 MB.
- CLI output: a text block, not a screenshot. No image tokens, and searchable.

## 2. Design

### When proof is required

New brief line: `Proof: auto | screenshots | video | none`. Missing means `auto`. A home file `proof` containing `off` turns the habit off for every task.

Precedence: brief `none`, then home `off`, then brief `screenshots` or `video`, then `auto`. Home `off` wins over a forcing brief, because the owner set it and briefs are written by the orchestrator.

In `auto` the session decides from its own diff and gives one line of reason:

| Changed | Proof |
| --- | --- |
| UI the user sees (components, pages, styles, templates) | screenshots; video if motion or multi-step |
| Generated documents, slides, images | screenshots of the first pages |
| Generated video | the video itself, cut and compressed to the limit |
| CLI or log output that users read | text block |
| Backend without visible output, docs, config, tests, refactor | none: no folder, no manifest, no `Verify:` line, no comment |

Levels and checks:

| Case | Budget |
| --- | --- |
| `Checks: full` | at most 6 screenshots (1440x900) and 1 recording of at most 30 s |
| `Checks: light` | at most 3 screenshots, no recording unless `Proof: video` |
| L0 | none unless the brief forces it |

The light `Checks` rule already says "no full screenshot sets"; the proof rule states that this small budget is allowed.

### Capture rules (go into the dispatch prompt)

1. Once, at the end: after the last code commit and the base merge.
2. Use only what the project or machine already has: its screenshot script, its Playwright, or system Chrome. Install nothing and add no dependency. If recording fails on a missing Playwright video tool (seen in the reference case), take screenshots only.
3. Stand-in or synthetic data only. No production, real tenants, real client names, tokens or `.env` values on screen. Pixels cannot be masked, so anything sensitive means no capture.
4. At most 5 minutes and one retry. A failed capture never blocks the result: write `Verify:` with the command and say why there is no capture.
5. Stop every process it started.
6. Look once, at the contact sheet. No re-capturing for looks.
7. Then run `unigent proof build` once. A script builds the PDF and any slideshow GIF, so it costs no model tokens beyond the command and the session never reads them.

### Storage and manifest

Files go to `.agent/tasks/<id>/proof/` in the worktree:

```json
{"sha": "<HEAD at capture>",
 "files": [{"file": "01-new-form.png", "kind": "image", "caption": "Site is optional; no Skip choice"},
           {"file": "output.txt", "kind": "text", "caption": "unigent status after the change"}]}
```

- **Never committed.** Dispatch writes `**/.agent/tasks/*/proof/` into the clone's `info/exclude`, under its own marker line, in both `Records` modes, before the session starts. The guard also refuses `git add -f` or a commit of `proof/`.
- **Collected.** `sync_task` copies `proof/` to the task folder under the git common dir in both modes (today commit mode copies only the named task files). Cleanup syncs before it removes a worktree, because ignored files do not protect a worktree from removal. Symlinks are skipped.
- `proof.py build` writes `screenshots.pdf` and, when there is no recording, `screenshots.gif` beside the images. The PDF uses headless Chrome, with images as data URIs and captions HTML-escaped, so model-written text cannot pull a local file into it. No Chrome or Chromium: no PDF, and the owner opens the images.
- A follow-up that reuses a task folder must replace or remove the old manifest and PDF.

### Upload by `unigent pr`

New `scripts/proof.py`, called for a new pull request and for one that already exists:

1. Find the proof: scan `unigent/tasks/*/branch.txt` for exactly this branch and take the newest task that has a manifest. (The "latest task" of the project is not enough: a later task may be on another branch.)
2. Staleness: if `git log --no-merges <sha>..<branch> ^<remote>/<target> -- . ':(exclude).agent'` is not empty, or the sha is unknown, head the comment "Captured at <sha>, older than the branch tip" with the commit count.
3. Validate, because the manifest is written by a model: plain file names inside `proof/`, no symlinks, allowed extensions that match the file's magic bytes, at most 8 files, 10 MB each, 25 MB in total.
4. Scrub captions, text blocks and the `Verify:` line with the existing `scrub`.
5. The comment holds the GIFs inline, with the captions as a list under each and the `Verify:` line. Upload names carry a content hash: `screenshots-1a2b3c4d.gif`. Azure attachment names must be unique in a pull request; "already exists" means list and reuse.
6. One comment per pull request:
   - GitHub: find our marker `<!-- unigent-proof:v1 <hash> -->` with `gh api .../issues/{n}/comments`. Same hash: do nothing. Otherwise post with `gh pr comment --attach` (GIFs referenced by path in the body), confirm it landed, then delete only our own older marked comment. Never `--edit-last`, which could overwrite another comment.
   - Azure DevOps: list, create and update threads with `az devops invoke` (JSON bodies, works with any existing sign-in); the marker is a thread property. Upload the binary with `AZURE_DEVOPS_EXT_PAT`, else the token from `az account get-access-token`, held in memory and never printed or put on a command line.
   - GitLab: `glab api` upload, then a merge request note with the same marker.
7. The PDF is never uploaded. Its local path is printed and shown in the report.
8. **Fallback** (GHES, old `gh`, no upload token, upload failure): post the comment with the file names, captions and `Verify:` line, and no local paths. With no CLI at all, print the local paths and the pull request link for the owner to drag in.
9. It never fails `unigent pr`. `--no-proof` skips it.

`unigent pr --dry-run` lists the local file paths (terminal only, never in the comment), sizes and captions, and says that uploading publishes them. The orchestrator already must show the dry run before the real run, so the owner can open the files before anything leaves the machine.

### The `Verify:` line

After `Branch:` in the result:

```
Verify: <hosted URL, or the exact command and local URL> - <what to look at>
```

- The session cannot know a pull request number before the PR exists. It writes the local command (and `{branch}`-based URL if the project has one).
- Optional per-project `Preview` setting, for example `https://deploy-preview-{pr}--example.netlify.app`. `unigent pr` fills `{pr}` and `{branch}` and puts the link in the comment and its output. It does not wait for the deployment.
- The orchestrator report shows the line and asks the owner to check the output, in the same message. No new turn, no `needs input`.

### Projects with a shared working branch

unigent opens no pull request from a shared branch, so there is no comment. They still get the capture, the PDF and the `Verify:` line, and the report names the PDF's path. This repo is such a project.

## 3. Changes per file

| File | Change |
| --- | --- |
| `templates/task-brief.md` | Add `Proof: auto \| screenshots \| video \| none` with one line of help. |
| `templates/task-result.md` | Add `Verify:` after `Branch:`: "only when the change has visible output". |
| `scripts/dispatch.sh` | Read and validate `Proof:` as `Checks:` is (unedited template line = auto; other values refused); read home `proof`; add `PROOF_RULE` (section 2, about 250 tokens) to the prompt and the in-place follow-up message; nothing for L0 unless forced; write the exclude entry; show it in `--dry-run`; ledger tag `proof=`. |
| `scripts/lib.sh` | `proof_exclude <path>` beside `records_exclude`, with its own marker. |
| `scripts/hooks/hook.py` | `sync_task` copies `proof/` in both modes and skips symlinks; the watchdog's interim result needs no change. |
| `scripts/cleanup.sh` | Sync before removing a worktree whenever it holds `proof/`, not only for Records local. |
| `scripts/hooks/guard.py` | Refuse `git add -f` / commit of `.agent/tasks/*/proof/`. |
| `scripts/proof.py` (new) | `build` (PDF and slideshow GIF from the manifest); find, validate, scrub, upload, comment, fallback, dry-run listing. |
| `bin/unigent` | Dispatch `unigent proof build` to `proof.py`. |
| `scripts/pr.sh` | `--no-proof`; call `proof.py ... \|\| echo "note: ..."` on both the existing-PR exit and the new-PR exits; print the preview link. |
| `scripts/pr.py` | Add `Verify` to `SECTIONS` so it is not swallowed by the section before it; add it to the PR description. |
| `scripts/questions.py` | Add `Verify` to the `Question:` terminator list. |
| `scripts/reg.py` | Add `Preview` to the `SIDE` settings. |
| `templates/orchestrator.md` | `Proof:` guidance for briefs; report block gains `Verify: <line>. Please check the output.` (6 lines, not 5); the pull request rule shows the proof files from the dry run; home `proof` is the owner's, never changed unasked. |
| `commands/pr.md` | Show the proof files from the dry run; say they will be published. |
| `panel/register.tsx` | Show `Verify` under the result (optional, can follow later). |
| `docs/spec.md`, `README.md` | Describe the habit and the settings. |
| `tests/e2e.sh` | See below. `CHANGELOG.md` and the version change only at release. |

New checks in `tests/e2e.sh` (with stub `gh` and `az`):

- **Negative: backend-only.** A task with no `proof/` folder: `unigent pr` makes no comment or upload call.
- `Proof: none` and home `off` put no capture rule in the prompt; a bad value is refused.
- After a commit-mode task with proof, `git status` is clean and no `proof/` file is in any commit.
- Proof survives worktree cleanup.
- Re-running `unigent pr` posts no second comment.
- A manifest naming `../x`, a symlink or a wrong file type is refused.
- `unigent proof build` makes the PDF and slideshow GIF, escapes captions, and degrades cleanly with no Chrome or `ffmpeg` (stubbed).
- No host receives the PDF.
- A later code commit marks the comment as older than the tip.
- Upload failure still exits 0 with the fallback.

The e2e suite can prove "no manifest, no comment". "A backend-only task captures nothing" is the model's judgement; check it once with a real L1 backend task before release.

## 4. Cost

### Reference case (task 20261228-1145, a team frontend project)

L1, sonnet, `Checks: light`: a dedicated capture task for two open Azure DevOps pull requests with a stand-in backend (both turned out to be merged already).

| Measure | Value |
| --- | --- |
| Dispatch to finished (ledger) | 11:45 to 11:53, about 8 min for both, including setting up the stand-in backend, upload and report |
| Output | 9 PNGs at 1440x900 (55 to 122 KB), 2 webm (1.5 MB each), 2 GIF (1.2 and 1.5 MB) |
| Model tokens, whole session (summed from the usage counters in its log) | output 26,766; cache writes 129,625; cache reads 2,622,763; 31 turns |
| Images the session opened | 14, so roughly 24,000 image tokens at 1,716 each, re-read on later turns |

This is the whole task, not the added cost inside a feature task: about **4 min and 13,000 output tokens per pull request** is a sensible upper figure. It also shows the cost this design cuts: 14 images opened one by one, against one contact sheet per task.

### Estimate per task with visible output

| Item | Time | Tokens |
| --- | --- | --- |
| Prompt rule | 0 | about 250 |
| Start app, write and run a capture script | 1 to 4 min | 3,000 to 13,000 output (upper figure from the reference case) |
| Screenshots | under 5 s | 0 |
| Recording and conversion (when needed) | about 40 s | 0 |
| PDF and slideshow GIF build | about 3 s | under 100 |
| Contact sheet review | under 5 s | about 1,200 |
| Manifest and `Verify:` line | a few seconds | about 200 |
| Upload by `unigent pr` | seconds | 0 beyond the command output |
| **Total** | **about 1 to 5 min** | **about 5,000 to 15,000, plus context re-reads** |

A static page sits at the low end; an app that needs stand-in services at the high end. The image, timing and size figures are measured or calculated; the split inside a feature task is an estimate until real tasks have run.

A backend-only task pays the prompt rule only (about 250 tokens).

Guardrails: the budgets and 5-minute cap above, the home `off` switch, `Proof: none`, and the ledger tag so `unigent report` can later compare task times with and without proof.

### Build estimate

L2 with the `diff` helper (it uploads files off the machine): about 1 h, possibly two tasks (capture and storage first, then upload). Each host upload needs one live trial.

## 5. Open questions for the owner

The owner liked the idea and set the format (GIF on the comment, PDF for local review). Questions 2 to 6 were not answered one by one; the proposed answers stand unless changed.

1. Default on? Proposed: `auto` for every project, with home `off` to disable.
2. Is the `pr --dry-run` listing enough of a look before images are uploaded, or should you have to open the files first?
3. Public repositories: upload there too (anyone can see them), or comment with names only? Proposed: names only unless the brief forces proof.
4. When the capture changes, the older unigent comment is deleted and a new one posted. Delete, or keep both? Uploaded files may stay on the host either way.
5. Capture files stay on your machine under the git common dir. Delete them after 30 days?
6. Shared-branch projects get no comment. Want a later `unigent proof <project> <pr-url>` for pull requests you open yourself?
7. Before/after pairs double the captures and need the old app running. Proposed: after only, unless the brief asks.
