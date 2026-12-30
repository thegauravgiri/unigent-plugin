# Task brief
Project: unigent-plugin
Goal: Research and propose (plan only, then stop for the owner) a lightweight "proof of output" habit for unigent task sessions: for changes with a visible result, the session captures screenshots or a short recording of the output, attaches them to the pull request as a comment when `unigent pr` opens it, and the result asks the owner to verify the output, with a hosted or preview link when one exists. It must not create overhead, exhaust resources or waste tokens.
Owner's request (verbatim): "I would like a video of the output for each changes, or screenshots (attach this to the PR comment) so that the developer could review. In this way we will have a good habit of doing manual review of the output. Also, i would suggest that you ask the user to verify the output (provide the hosted link) for verification. ... but this shouldn't create a overhead or exhaustion of resources or wastage of token. Research properly about this and improve"
Research (cite sources): how good teams do visual review of PRs (screenshots or GIFs in PR descriptions, preview deployments such as Vercel/Netlify/Azure Static Web Apps PR environments, Playwright screenshots and video recording, visual regression tools); how to attach images to PRs on GitHub (gh has no attachment upload: what works), Azure DevOps (PR attachments REST API via az devops invoke) and GitLab (uploads API); token cost of screenshots for the model (image tokens per image at common sizes, from Anthropic's docs) and how to keep the session from looking at many images; time cost of headless capture; when a recording is worth it versus screenshots.
Design to propose:
- When proof is required: only for changes with visible output (UI, generated documents, videos, CLI output that users read); skipped for backend-only, docs, config. How the session decides, and a brief field to force or skip it (e.g. `Proof: auto|screenshots|video|none`).
- Capture once at the end of the task, a small fixed budget (for example at most 6 screenshots and one recording of at most 30 s, compressed), stored in the task folder (respecting Records local: never committed to the project repo), reviewed by the session once, with a manifest.
- `unigent pr` uploads the manifest's files and posts one "Screenshots for review" comment per PR on GitHub, Azure DevOps and GitLab, idempotently (no duplicate comment on re-run), falling back to a link list when upload is not possible.
- Result format gains a `Verify:` line: the hosted/preview URL or the exact local command and URL, and what to look at; the orchestrator report shows it and asks the owner to verify, without extra turns.
- Cost guardrails: measured time and token budget per task, `Checks: light` interplay, a home setting to turn it off.
Reference case: a team frontend project's task 20261228-1145-capture-screenshots-and (screenshots and a recording attached to Azure DevOps two pull requests), read its result.md and timings when it finishes, through `unigent home <team-project>`.
Done when: docs/proposals/proof-of-output.md exists with the research, the design, the exact changes per file (task template, result template, dispatch, pr, orchestrator rules), cost estimates from measured numbers, and open questions; the plan helper's review is recorded. Negative case: the proposal shows a backend-only task produces no capture and no PR comment.
Helper: plan, because this changes the task template, the result format and the pr command that every project uses; a wrong design costs more than 30 minutes to redo.
Estimates: from measured velocity in the home ledger (L1 about 20 min, L2 about 1 h), not human days.
Fixes: none
Trial: none
Checks: light
Live change: no
Time check: none
Out of bounds: plan only, no code changes yet; no AI attribution; nothing pushed.
Needs owner approval for: push, deploy, delete, building the proposal
Final message: use the task result format
