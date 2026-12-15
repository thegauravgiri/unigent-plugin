# unigent workflows: plan

Dec 15, 2026 · reviewed plan, replaces `workflows-draft.md` · built on the same day, not yet released

How a task gets a second opinion when it needs one, and what to fix before adding that. It extends `spec.md` and keeps its levels L0 to L3.

Numbers in square brackets point to [Sources](#sources). "Assumed (untested)" marks a statement about Claude Code that no source or test confirms.

## Status

| Part | State | Where |
| --- | --- | --- |
| Phase 1, task 1: cleanup and caps | Built | `cleanup.sh`, `dispatch.sh`, `lib.sh` |
| Phase 1, task 2: registry | Built | `hook.py`, `status.sh` |
| Phase 1, task 3: templates and patterns | Built | `templates/`, `patterns-proposed.md` |
| Phase 2: the helper line | Built | `dispatch.sh`, `verifier.md`, `templates/`, `spec.md` |
| Phase 3: trial tooling | Built | `trial_report.py`, `trial.md` |
| Phase 3: the two-week trial | Not started | The owner picks the projects |

All checks run against a stub `claude`. Still to confirm with the real one:

- **T9**: a lead continues by itself when its helper finishes. Seen three times in this task, not yet on the sandbox.
- **T10**: an L2 lead can start only the allowed helper, and only one at a time.
- **Helper wait**: the real Stop hook input lists the running helper in `background_tasks`, so the project stays `working`.
- **Idle notice**: whether Claude Code sends `idle_prompt` to background sessions at all. The fix is harmless if it does not.

The phase sections below are the plan as it was approved, with notes where the build differs.

## Summary

- One fresh lead session per task does the work. This is the "PM" of the project, without a permanent session.
- At L2 the lead gets **one helper**, named in the brief: a critic for the plan, a verifier for the diff, or a researcher for heavy reading.
- The critic is the existing `unigent:verifier` role given a plan instead of a diff. No new roles.
- Projects share knowledge through files. The next lead gets the previous task's `handoff.md`.
- The owner makes every merge, push and deploy decision, and approves high-risk plans.
- Phase 1 fixed the session tracking and cleanup bugs first. One of them fired every time a lead waited for a helper.

## Workflow

```
owner ──▶ orchestrator: pick project and level, write the brief (with a Helper line at L2)
              │  attaches: last handoff.md, named patterns, linked project's handoff
              ▼
          lead (fresh session, own worktree)
              ├─ 1 plan      plan.md
              │     └─ Helper: plan ──▶ critic, 1 round, a 2nd only after blocking issues
              │     └─ high-risk plan, or still disagreeing ──▶ owner decides
              ├─ 2 build     the lead writes (Helper: research reads for it)
              ├─ 3 verify    "Done when" and the negative test
              │     └─ Helper: diff ──▶ verifier checks the diff against the criteria
              └─ 4 report    result.md, handoff.md (with deploy steps for a live change)
              ▼
          owner: review, merge, push, deploy
```

## Levels

The spec's levels stay as they are. This plan only says what L2's one helper is for.

| Level | Agents | Approval |
| --- | --- | --- |
| L0 | One short run | None |
| L1 (default) | The lead alone, with a self-check | None |
| L2 | The lead plus one helper: `plan`, `diff` or `research` | Orchestrator, with a one-line reason |
| L3 | The lead plus up to 3 helpers, including parallel builders | The owner |

A task that needs both a plan critique and a diff check is an L3 task, so the owner approves the cost. Models stay at the script defaults: Sonnet for the L1 and L2 lead, Opus for an L3 lead, Sonnet for the verifier, Haiku for the researcher.

### Which helper

| Helper | Use when | Why |
| --- | --- | --- |
| `diff` | The change is live-facing or touches security, and the criteria can be checked by running something | Best supported: Anthropic says a verification subagent "consistently works well across domains" because it needs little context [1] |
| `plan` | A wrong plan would cost more than about 30 minutes to redo: data model, shared API, work across modules | Least proven: no source measures plan critique on coding work, so the trial tests it |
| `research` | Reading would fill the lead's context | Helpers return a short summary and keep the reading out of the lead's context [2] |

If none of these applies, the task is L1.

## Plan critique

1. The lead writes `plan.md`.
2. The critic gets the brief, `plan.md` and the files the plan names. It does not get the lead's reasoning.
3. It returns at most 10 issues. A blocking issue must name the concrete failure. Everything else is a suggestion and never stops the work.
4. The lead answers each blocking issue in `plan.md`: accepted, or rejected with a reason.
5. A second round runs only if round 1 had blocking issues. There is no third.
6. If a blocking issue is still open, the lead ends with `Status: needs input` and gives both positions as options.

**High-risk plans** touch production, data migrations, authentication or billing. The owner approves these before the build, whether or not a critic ran. A lead that finds such work mid-task at any level stops and asks.

**Why this is not a split by job title.** Anthropic found that planner, implementer, tester and reviewer agents "spent more tokens on coordination than on actual work" [1]. Here one lead plans, builds and reports. The critic only adds a context that did not write the plan, because agents "reliably skew positive when grading their own work" [3]. The source saw this most on subjective work such as design, and to a lesser degree on work with checkable results.

**Why not plan mode.** Plan mode presents the plan and asks how to proceed [4]. A background session has nobody to answer, so it would probably wait there: assumed (untested). `plan.md` plus `Status: needs input` does the same job.

## Live changes

Auto mode blocks production deploys by default [4], so the owner deploys. For a change that will go live, the lead writes into `handoff.md`:

- the exact deploy command
- a smoke test, with a request as large as the biggest real one
- the rollback command
- limits the change could hit, such as URL length, payload size or timeouts

The large request matters. On 15 December a gateway deploy caused a 520 outage because the system prompt also travelled in the URL and grew past the limit.

## Continuity between tasks and projects

| Need | Use | Not |
| --- | --- | --- |
| What happened last in this project | The last task's `handoff.md`, attached by the orchestrator | A permanent PM session |
| Lasting project rules | The project's CLAUDE.md | A second memory file |
| A linked project's interface | That project's latest `handoff.md`, same client group only | A chat between PMs |

The orchestrator checks the Group column before it attaches another project's file. This is an instruction, not a mechanical check. If linking becomes common, `dispatch.sh` should enforce it. Handoffs are not masked by the hooks. The template already forbids credentials and client data, and that rule now matters more because the file is passed on.

## What it costs

- Anthropic measured 3 to 10 times the tokens of a single agent for equivalent tasks [1]. The often quoted 15 times is against chat, on research tasks [5].
- In this task the critic used about 35,000 tokens and 32 seconds on two documents, and about 54,000 tokens and 88 seconds in round 2, when it also read the scripts. The researcher used about 93,000 tokens and under 2 minutes. This is one task, so treat it as a rough size.
- On a subscription within plan usage, the lead's cache lasts one hour and a helper's lasts five minutes [6]. An owner answer within the hour is cheap. A later one reprocesses the whole conversation [12].

## Phase 1 tasks

Three tasks for this repository, each at L1, in this order. All need the owner's approval because they change code or shipped templates.

"Reproduced" means a stub `claude` in a throwaway HOME showed that unigent's script behaves this way. It does not prove that the real CLI sent the same input on the day. "Seen live" means it happened in this task's own session on Claude Code 2.1.347. Setups are in this task's `plan.md`, cases A to H. The line numbers refer to the code before the fixes.

Every task also has to pass the existing suite: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin bash tests/e2e.sh`.

### 1. Cleanup keeps unmerged work, and the L3 cap works

**Problem**

- `cleanup.sh:80` calls `claude rm` first and checks the merge only if that refuses. `claude rm` stops refusing once the commits are on a remote branch [7], so a pushed but unmerged worktree is removed. Reproduced (D).
- A session that waits for the owner's answer and has no commits yet looks finished and merged, so `unigent cleanup <project>` can remove it. Reproduced in the stub for a session without a result (F).
- `dispatch.sh:118` looks for `-L3` in the state column instead of the name column, so a second L3 task is never refused. Reproduced (E).

**Files**: `scripts/cleanup.sh`, `scripts/dispatch.sh`, `tests/e2e.sh` (the stub must log `rm` calls).

**Change**

- Before calling `claude rm`, find the session's worktree. The task ID is the session name without `<project>-` and `-L<n>`. Read `worktree.txt` in that task's folder, or else look for `.claude/worktrees/*/.agent/tasks/<id>`.
- Keep the session, and say why, if that worktree is unmerged or has uncommitted or untracked files.
- If no worktree is found, keep the session while the project has any unmerged worktree, because it could be that one.
- Skip the registry's current session while its status is `working` or `needs-input`.
- Match `-L3` at the end of the tab-separated third column.

**Done when** these new checks pass:

| Check | Expected |
| --- | --- |
| `cleanup keeps pushed unmerged` | No `rm` call, output says "kept"; for a `done` and for a `stopped` session |
| `cleanup keeps unknown worktree` | No `rm` call when `worktree.txt` is missing and an unmerged worktree exists |
| `cleanup keeps waiting session` | No `rm` call while the registry says `needs-input` |
| `cleanup removes merged` (negative test) | A merged, finished session is still removed |
| `second L3 queued` | Exit 2, "an L3 task is already running" |
| `L3 allowed beside L1` (negative test) | Dry run passes while an L1 task works |

**Built in addition**: the owner hit a wrong session count on December 15. The orchestrator's own background session took one of the two slots. Now only task sessions that are working count. Checks: `orchestrator not counted`, `waiting sessions not counted`, and the negative test `two working still queue a third`.

**Known limit**: a branch merged by squash or rebase does not count as merged, so its worktree stays until the owner removes it. That is the safe side.

### 2. The registry tells the truth about a session

**Problem**

- A lead that ends its turn to wait for a helper is marked `needs-input`, and the notify hook runs. Reproduced (B) and seen live (H): the registry changed within 4 seconds, while `claude agents` listed the session as working and busy until the helper finished.
- A Notification after a finished task sets `needs-input` again (`hook.py`, `waiting`). Reproduced (A). Claude Code sends an `idle_prompt` notification about 60 seconds after a turn ends [8]. That it fires in background sessions is assumed (untested).
- A session that is no longer listed stays `working` forever. Reproduced (C).

**Files**: `scripts/hooks/hook.py`, `scripts/status.sh`, `tests/e2e.sh`.

**Change**

- In `notify`, when the message is not a result and `background_tasks` holds a running entry of type `subagent`, leave the registry alone and send no notification. Claude Code provides this field to tell "done" from "paused waiting for background work" [8]. Ignore other types: a dev server that never ends must not hide a question. A helper ends by itself or the watchdog stops the session, and the lead's next turn runs the hook again.
- In `waiting`, act on a Notification only if `notification_type` is `permission_prompt`, `elicitation_dialog` or `elicitation_url_dialog` [8], or is missing.
- In `status.sh`, set `stopped` when the registry says `working`, the session is not listed, there is no result, and `claude agents` succeeded. `agents_json` turns a failure into an empty list, so `status.sh` must test the raw call itself. Do not change the exit code of `agents_json`: its callers run under `set -e`.

**Done when** these new checks pass:

| Check | Expected |
| --- | --- |
| `helper wait stays working` | `working` after a Stop with a running `subagent` entry |
| `question beside a server still asks` (negative test) | `needs-input` when the only entry is of type `shell` |
| `result beside a helper still lands` (negative test) | `needs-input` for a `Status: needs input` message with a `subagent` entry |
| `plain question still asks` (negative test) | `needs-input` when `background_tasks` is empty or missing |
| `idle notice keeps idle` | `idle` after a done result and an `idle_prompt` |
| `permission prompt still asks` (negative test) | `needs-input` |
| `unlisted session stopped` | `stopped` |
| `agents failure changes nothing` (negative test) | `working` when `claude agents` exits 1 |

One live check on the sandbox project: an L2 task with a helper runs to its result without showing `needs-input` on the way.

### 3. Templates and orchestrator rules

**Problem**: repeated identical idle notices, the deploy outage, and tasks that ran out of time on full test suites or slow renders.

**Files**: `templates/orchestrator.md`, `templates/task-brief.md`, `templates/handoff.md`.

**Change**

- `orchestrator.md`: on an idle notice, run `unigent status`. Report only if there is a new result or question. If the task is still working, subscribe again and say nothing. A subscription sends one notice, when a turn ends with nothing queued [10]. So repeats probably come from subscribing again between turns: assumed (untested).
- `task-brief.md`: add `Live change: yes | no` and `Time check: <the slowest step and how to sample it first>`.
- `handoff.md`: add `Deploy (live changes only):` with the four items from [Live changes](#live-changes).

**Done when**: new checks find the added lines in `unigent template task-brief` and `unigent template handoff`, find the idle-notice rule in the home's synced `orchestrator.md`, and a brief without the new lines still dispatches (negative test). Whether the orchestrator follows the rule shows only in use, so count repeated notices during the trial.

### Patterns for the owner to add

These are lessons, not code. They go through the knowledge inbox as usual.

- **Streaming logs**: `rtk` holds back the output of commands that never end, such as `wrangler tail`. Run those with `rtk bypass`.
- **Slow media work**: time one short sample first. A single `ffmpeg` pass took 4 to 6 minutes per version, where per-frame Python on 4K HDR would have taken hours. Do not run heavy renders in parallel.
- **Browser tests**: run the affected tests while working and the full suite once at the end. Ask for a larger `--budget` if the full suite alone needs it.

## Phase 2: the helper line

The plan was to start only after Phase 1 was merged and the spec's tests T9 (the lead wakes up) and T10 (role limits) had passed on the sandbox project. The owner waived that, so both are still to be confirmed live. T9 has worked twice: in this task the lead continued by itself after the researcher and after the second critique (Claude Code 2.1.347). If it fails on the sandbox, the spec's fallback is `CLAUDE_CODE_FORK_SUBAGENT=0`, which lets Claude wait for a helper inside its turn [9]. That it works with `claude --bg` is assumed (untested).

| File | Change |
| --- | --- |
| `templates/task-brief.md` | `Helper: none \| plan \| diff \| research` and a reason |
| `agents/verifier.md` | A plan mode: input, at most 10 issues, blocking or suggestion, reply format |
| `templates/orchestrator.md` | The "Which helper" table, and attaching the last `handoff.md` |
| `docs/spec.md` | The edits below |

No new dispatch flags are needed. `dispatch.sh` reads the `Helper:` line, refuses a helper below L2, and adds that helper's rules to the session prompt. It also copies the project's last `handoff.md` into the task's `context/` folder, so the orchestrator does not have to attach it.

Edits made to `spec.md`:

- The L2 row names the three uses of the helper.
- The line "only the lead session spawns subagents, and only at L3" becomes "at L2 and L3". It contradicts the spec's own L2 row.
- `.agent/tasks/` is described as gitignored, but task records are now committed with the work.

## Phase 3: trial

Two weeks on two projects. It gives a signal, not proof: the number of tasks will be small.

**Method**: take tasks that meet the `plan` condition and alternate. The first gets `Helper: plan`, the next runs at L1. High-risk plans go to the owner in both cases.

| Metric | How to collect it |
| --- | --- |
| Critic hits | The lead writes `critique.md` with a line `Blocking: n · accepted: n · plan changed: yes/no` |
| Time to done | Ledger: from `dispatched` to the last `finished` row of the task |
| Owner questions | Ledger: `finished` rows with `needs-input` for the task |
| Rework | Follow-up briefs carry `Fixes: <task-id>`; count them within 7 days of the merge |
| Usage | `unigent usage --json` before and after. Other sessions and chat share the limit, so read it as a trend |

`unigent trial-report` computes this table and applies the rule. The guide is in [trial.md](trial.md). Two details differ from the plan: the comparison tasks carry `Trial: control` in the brief, because the ledger could not tell them apart otherwise, and rework counts from the task's finish, because the ledger does not know the merge date.

**Decide by this rule**, set before the trial starts. The numbers are starting guesses.

- **Keep** the plan critic if at least 1 in 3 critiques changed the plan through an accepted blocking issue, and the median task took at most 10 minutes longer than without it.
- **Drop** it if fewer than 1 in 6 did.
- **In between, or fewer than 6 critiques**: the owner decides from the `critique.md` files.

## What changed from the draft and why

| Draft | Now | Why |
| --- | --- | --- |
| Reviewer at L1; researcher and critic together at L2 | Spec levels unchanged, one helper at L2 | Critique 1: contradicted the spec's caps |
| New critic and reviewer roles on a cheaper model | The verifier in plan or diff mode, on Sonnet | Critique 1 and 9: the spec gives the verifier these duties and the middle tier |
| `--plan-review` and `--review` flags | One `Helper:` line in the brief | Critique 8: fewer parts; `dispatch.sh` already allows it |
| Gate and review treated as equally useful | `diff` first, `plan` on trial | Source [1] supports verification; nothing found measures plan critique on code |
| Critique until both agree, two rounds | One round, a second only after blocking issues, then the owner | Critique 6; source [3]: in its design experiments, gains levelled off |
| Helpers assumed to report back reliably | T9 and T10 are entry conditions, with a named fallback | Critique 2; source [9] |
| Phase 1 as a table of eleven failures | Three tasks with files, checks and negative tests; patterns listed apart | Critique 3 |
| Repeated idle notices "reproduced or assumed" | A rule change, with the cause marked as assumed | Critique 3; source [10] |
| Memory card `state.md` | Attach the last `handoff.md` | Critique 5 and 7: no location, masking or drift control; the handoff already exists |
| Shared `contracts.md` | The linked project's `handoff.md` | Critique 5 and 8: defer until the trial shows a need |
| Project roles preferred | Deferred | Critique 8: they bypass the rule that roles change only between tasks |
| Trial: "keep what helps" | A comparison group and a keep rule | Critique 4 |
| Phase 1 fixes described in a phrase | Round 2 gaps closed: how to find a worktree, a failing `claude agents`, a question asked beside a running server | Second critique, all three blocking issues accepted |
| Transient `needs-input` known only from the stub | Seen live, and fixed with the `background_tasks` field alone | Live sample (H); source [8] |

**Not followed**: critique 3 wanted the deploy check moved to Phase 2. It stays in Phase 1 because it is a few template lines and the missing check caused an outage.

**Not reviewed again**: the edits made after the second critique, because the plan allows two rounds. They are limited to the points that critique raised and the live sample.

## Rejected ideas

| Idea | Why not |
| --- | --- |
| A long-lived PM session per project | Every request resends a growing context, and after the cache lifetime the full context is processed again [12] |
| PMs that talk to each other | Claude Code throttles fast message loops, but slow ones can run to thousands of messages, and each counts toward usage [10]. A chat also leaves no record in the repository |
| Debate until both agree | No natural end, and it rewards giving in. Two rounds and an owner decision are cheaper |
| The lead critiques its own plan instead | Models struggle to correct their own reasoning without outside feedback, and sometimes get worse [11] |
| A critic on every task | Multi-agent work costs 3 to 10 times a single agent [1]; most tasks are small enough for L1 |
| Agent teams | Already out of scope in the spec, and about 7 times the tokens of a standard session when teammates run in plan mode [12] |

## Decisions

The owner took these on December 15, 2026.

1. Build all three phases at once. The gate before Phase 2 (Phase 1 merged, T9 and T10 passed) is waived.
2. One L2 task does not get both a plan critic and a diff check. Both together need L3.
3. The memory card and contract files wait. Look again after the trial if leads keep rediscovering the same facts, or two projects break each other's interface.
4. The trial projects are chosen later. Recommended: two active ones with tests that run in a few minutes, in different client groups.
5. The `rtk` hook is a setting on the owner's machine, so it is described in `patterns-proposed.md` and not changed here.

## Sources

Read on December 15, 2026 unless marked. Claude Code pages are undated.

1. Anthropic, [When to use multi-agent systems](https://claude.com/blog/building-multi-agent-systems-when-and-how-to-use-them), Jan 23, 2026
2. Anthropic, [Effective context engineering](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents), Sep 29, 2025
3. Anthropic, [Harness design for long-running apps](https://www.anthropic.com/engineering/harness-design-long-running-apps), Mar 24, 2026. One author's experiments
4. Claude Code, [Permission modes](https://code.claude.com/docs/en/permission-modes)
5. Anthropic, [Multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system), Jun 13, 2025
6. Claude Code, [Prompt caching](https://code.claude.com/docs/en/prompt-caching)
7. Claude Code, [Errors: commits that are not pushed anywhere](https://code.claude.com/docs/en/errors#worktree-has-commits-that-are-not-pushed-anywhere)
8. Claude Code, [Hooks](https://code.claude.com/docs/en/hooks)
9. Claude Code, [Subagents](https://code.claude.com/docs/en/sub-agents). It describes the setting for terminal, VS Code and desktop sessions
10. Claude Code, [Cross-session messaging](https://code.claude.com/docs/en/cross-session-messaging)
11. Huang et al., [LLMs Cannot Self-Correct Reasoning Yet](https://arxiv.org/abs/2310.01798), Oct 2023. Abstract only
12. Claude Code, [Costs](https://code.claude.com/docs/en/costs)

The full research brief and both critiques are in `.agent/tasks/20261215-1328-turn-the-proposed-unigen/`.
