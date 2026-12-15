# Plan

1. Read spec.md, the scripts and the role files. Done.
2. Researcher (web) runs in parallel with the draft. Its brief is saved as research.md.
3. Reproduce the observed failures with a stub `claude` in a throwaway HOME, so Phase 1 tasks name real causes. Done, see "Reproductions".
4. Write docs/workflows-draft.md: the proposal, fitted to the spec's terms. Commit.
5. Critic (unigent:verifier) reads only the draft and spec.md. Issues tagged blocking or suggestion, saved as critique-1.md.
6. Merge critique and research into docs/workflows.md.
7. If round 1 had blocking issues: one more round on the revised plan (critique-2.md). Still disagreeing: Status: needs input with both positions.
8. Negative check: every claim about Claude Code behaviour or published guidance has a source or "assumed (untested)".
9. result.md, handoff.md, commit. No push, no code changes.

Subagent budget: 2 (researcher, critic), one at a time per role.

## Reproductions (15 Dec, stub claude, throwaway HOME, v0.2.3 plus branch-names)

| ID | Setup | Result |
| --- | --- | --- |
| A | Stop hook with `Status: done`, then a Notification (idle) | registry goes idle, then needs-input |
| B | Stop hook with an interim message while a helper runs | registry goes to needs-input and the owner is notified |
| C | Registry says working, session not listed, no result.md, `unigent status` | stays working |
| D | Finished session, worktree branch not merged, `claude rm` succeeds | cleanup removes the session; it checks the merge only after a refusal |
| E | One L3 working elsewhere, dispatch a second L3 with --approved --dry-run | "checks passed": the cap greps column 2 (state), the name is column 3 |

Added after the relaunch at 13:40 (same brief; session bb87617b is stopped, 3d7c5d76 continues in this worktree):

| ID | Setup | Result |
| --- | --- | --- |
| F | Session listed as working and idle (a lead waiting for a helper), no result.md | `status` sets idle; `cleanup <project>` calls `claude rm` on it |
| G | `claude agents` exits 1 while a session works | stays working (correct; the fix for C must keep this) |

Progress: steps 1 to 5 done. Next: step 6.
| H | Live, Claude Code 2.1.347: this session's turn ended at 13:44:16 with the critic running; sampled every 5 s | registry `working` at 13:44:15, `needs-input` at 13:44:20; `claude agents` listed `working`/`busy` in all samples to 13:45:59. A background shell (the sampler) ran too, so "busy" may not come from the helper alone |

H means case F (listed as idle during a helper wait) was not seen live. Steps 6 to 8 done after critique round 2.
