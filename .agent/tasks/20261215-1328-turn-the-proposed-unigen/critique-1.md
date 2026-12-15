# Critique, round 1 (unigent:verifier, read only the draft and spec.md)

Condensed from the critic's reply; the meaning is unchanged. Blocking: 5. Suggestions: 4.

| # | Tag | Problem | Fix it asked for |
| --- | --- | --- | --- |
| 1 | blocking | Levels changed without saying so: a reviewer at L1 and two helpers at L2 contradict the spec; critic and reviewer are the verifier under new names | Make them the verifier in plan mode and diff mode; a gate uses L2's one helper |
| 2 | blocking | The gate depends on a background lead waking when its helper finishes, which the spec marks untested (T9, T10); no argument why a critic is not a job-title split | T9 and T10 as entry conditions, name the fallback, argue the context boundary |
| 3 | blocking | Phase 1 cannot be dispatched: no files, tests, order or "Done when"; patterns and workflow features mixed in; stub results called "reproduced" without the limit | Split code fixes from patterns, add checks and acceptance, hold the assumed row, state the stub limit |
| 4 | blocking | The trial has no comparison, no threshold and too few tasks to prove savings | Fix a keep rule beforehand, measure added time, call it a signal |
| 5 | blocking | state.md and contracts.md have no location, secret masking, git rule or enforced group check | State all four, plus a negative test across groups |
| 6 | suggestion | No cap on critic output; a lead that discovers high risk mid-task has no route | Let the lead raise it; cap output at about 10 issues |
| 7 | suggestion | The card costs every task and drifts when rewritten | Attach at L1 and above only; append, owner prunes |
| 8 | suggestion | Five moving parts at once; project roles bypass the install rules | Build the gate and reviewer first, defer the rest |
| 9 | suggestion | "Cheaper model" contradicts the spec's Middle tier for the verifier | Name the tier |

Found no problem with: rejecting a long-lived PM and PM chat, owner-only merge/push/deploy, off by default, the two-round cap.
