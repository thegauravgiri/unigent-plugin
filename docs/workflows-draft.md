# unigent workflows: draft

Dec 15, 2026 · draft for review, superseded by `workflows.md`

How a task moves from request to merge when a project needs more than one agent. This draft extends `spec.md` and uses its terms: levels L0 to L3, lead, researcher, verifier, builder, task workspace. Nothing here is built yet.

## Goal

The owner wants role-based work in every project: a lead that plans, a second agent that criticises the plan until both agree, helpers for reading and building, and a reviewer. This happens only when the task needs it. The owner keeps every decision about merge, push and deploy. The workflow must save tokens and time compared with the rework it prevents.

## Workflow

```
owner ──▶ orchestrator: route, guard cost and client group, write brief + flags
              │  attaches: memory card, project roles, linked contracts and handoffs
              ▼
          lead (one fresh session per task)
              │
              ├─ 1 plan ──▶ [plan gate: critic, max 2 rounds] ──▶ disagree or high risk: owner
              ├─ 2 build     lead writes; researcher for heavy reading; builders at L3 only
              ├─ 3 review    [reviewer: diff + criteria]
              ├─ 4 verify    "Done when", negative test, pre-deploy check for live changes
              └─ 5 report    result.md, handoff.md, memory card, contracts
              ▼
          owner: review, merge, push, deploy
```

Steps in square brackets run only when the brief's flags ask for them.

## Roles

| Role | Runs as | Does | Never does |
| --- | --- | --- | --- |
| Orchestrator | The owner's session | Routes, guards cost and client groups, writes the brief, relays questions | Project work |
| Lead | One fresh background session per task; the "PM" | Plans, builds, coordinates helpers, reports | Push, deploy, merge |
| Critic | Read-only subagent on a cheaper model | Reads the plan and the brief; returns issues tagged blocking or suggestion | Edits, rewrites the plan |
| Researcher | Read-only subagent | Reads large material, returns a short sourced brief | Edits |
| Builder | Subagent in its own worktree, L3 only | Writes one independent part | Touches files outside its part |
| Reviewer | Read-only subagent on a cheaper model | Reads the diff and the criteria; returns issues tagged blocking or suggestion | Edits |

Project roles in `.claude/agents/` are preferred over unigent's generic roles, because they know the project's stack and rules.

## The brief

The orchestrator adds two flags to the task brief:

- `Plan gate: yes | no`. Yes when the task touches several modules, changes a contract or data, or is hard to undo.
- `Review: yes | no`. Yes when the change is live-facing, security-relevant or large.

It also attaches three kinds of context, copied into the task folder's `context/`:

- **Memory card** (`state.md`, at most 1,500 tokens): what the project is doing now, recent decisions, known traps, open work. Every lead updates it at the end of a task.
- **Project workflow**: the roles in the project's `.claude/agents/`.
- **Contracts**: `contracts.md` and the latest `handoff.md` of linked projects in the same client group. Never across groups.

## Plan gate

1. The lead writes `plan.md`.
2. The critic gets the brief and the plan, not the lead's reasoning. It returns issues tagged blocking or suggestion.
3. The lead fixes blocking issues and sends the plan back once. Two rounds at most.
4. Still disagreeing: `Status: needs input`, with both positions as options.
5. A high-risk plan (production, data migration, auth, billing) needs the owner's approval even when both agree.

## Review and verify

- The reviewer sees the diff and the criteria. It does not see the lead's reasoning.
- The lead fixes blocking issues. Two rounds at most, then the owner decides.
- Verify runs "Done when", including the negative test.
- For a change that will go live, the lead also runs a pre-deploy check and writes down the deploy command, a smoke test and the rollback.

## Levels and models

| Level | Agents | Approval |
| --- | --- | --- |
| L0 | One short run | None |
| L1 | Lead, plus the reviewer if flagged | None |
| L2 | L1 plus the researcher, and the critic if flagged | Orchestrator, with a reason |
| L3 | L2 plus parallel builders | The owner |

The lead runs on Sonnet. Critic and reviewer run on a cheaper model. Opus only when the owner asks.

## Projects that talk to each other

There is no long-lived PM per project and no chat between PMs.

- A long-lived PM session grows its context with every task and pays to reload it after each idle period.
- A chat between PMs is hard to audit, can deadlock, and spends tokens on both sides of every message.

A fresh lead reads the memory card instead. Linked projects share `contracts.md` files inside the client group: API shapes, events, versions and who owns them. The lead that changes a contract updates the file; the next lead on the other side reads it.

## Phase 1: fix what failed

Failures seen on 14 and 15 December. The causes marked "reproduced" were confirmed with a stub `claude` in a throwaway home.

| Failure | Cause | Fix |
| --- | --- | --- |
| Cleanup removed worktrees that were pushed but not merged | Reproduced: `cleanup.sh` calls `claude rm` first and checks the merge only when that refuses | Check the merge first |
| Registry stuck at needs-input after a finished task | Reproduced: the Notification hook sets needs-input without looking at the recorded result | Ignore idle notices after a result |
| Transient needs-input while a helper runs | Reproduced: any turn that ends without a result counts as a question | Only a question counts |
| Registry stuck at working | Reproduced: a session that is no longer listed keeps its old status | Mark it stopped |
| Repeated identical idle notices | Assumed: one notice per idle period, and a lead goes idle several times | Report once per result |
| Two L3 tasks can run at once | Reproduced: the cap looks at the wrong column | Read the name column |
| Live log output arrived late | `rtk` buffers the output of commands that never end | A pattern: bypass it for streaming commands |
| A gateway deploy caused a 520 outage | The system prompt also travelled in the URL and grew past the limit | Pre-deploy check with a real-size request |
| A video render would have taken hours | Per-frame Python on 4K HDR, three in parallel | A pattern: time a short sample first, prefer one ffmpeg pass |
| A browser-test session ran out of its 30 minutes | Full suites on every run | A pattern: targeted tests first, one full run at the end, `--budget` for suites |
| Task sessions cannot deploy | Auto mode blocks deploys | The lead hands over the deploy command, smoke test and rollback |

## Phase 2: the workflow, behind flags

- Memory card, written by the lead and attached at dispatch.
- Project roles preferred over generic roles.
- Plan gate: `dispatch --plan-review`.
- Reviewer: `dispatch --review`.
- Contracts inside a client group.

Everything is off by default.

## Phase 3: trial

Two weeks on two projects. Measure:

- rework: tasks that needed a follow-up fix
- time from dispatch to done
- questions to the owner per task
- critic hit rate: blocking issues that changed the plan
- usage: plan percentage before and after

Keep what helps and remove the rest.

## Risks

| Risk | Mitigation |
| --- | --- |
| The critic invents issues to look useful | Blocking needs a concrete failure; suggestions never block |
| The gate costs more than the rework it prevents | Off by default, on only for flagged tasks, measured in the trial |
| The memory card goes stale or grows | Size cap, rewritten at each task, checked against the code before use |
| Contracts drift from the code | The contract names the source file and commit |
| Helpers stall the lead | Waits are bounded by the level's time budget |
