Blocking: 5 · accepted: 5 · plan changed: yes

Plan critic: unigent:verifier, plan mode. Round 1: revise. Round 2: go, no new blocking issue.

| # | Blocking issue (round 1) | Answer |
| --- | --- | --- |
| 1 | `hook.py home` gives the project's latest task, not the branch's: proof silently missed. | Accepted: find the task by branch.txt. |
| 2 | No rule for a manifest sha behind the branch tip: old screenshots posted as current. | Accepted: capture after the base merge; label stale proof; follow-ups replace or remove the manifest. |
| 3 | "Never committed" relied on the session writing a .gitignore. | Accepted: dispatch writes info/exclude in both Records modes; guard backs it up. |
| 4 | Azure comment needed an AAD token that PAT and `az devops login` users lack. | Accepted: threads via `az devops invoke`; token only for the binary upload. |
| 5 | Azure attachment names must be unique in a PR (from API knowledge, untested). | Accepted: content hash in names. |

Non-blocking (all accepted, in the proposal): {branch} vs {pr} and the report's Verify line; dry run shows local paths as the owner's look; scrub captions, no local paths in comments; cleanup sync gate and symlinks; Proof validated like Checks; pr never aborts on upload failure; e2e can only prove "no manifest, no comment"; estimates from a real app; `glab --form` fallback; `**/` in the exclude pattern.

plan.md records the outline and round 1 answers; the proposal carries only the revised design.
