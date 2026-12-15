# The plan-critic trial

How to find out whether a plan critic is worth its time in your projects. The tooling is ready. The trial itself starts when you choose two projects.

It gives a signal, not proof: two weeks produce a small number of tasks.

## Before you start

1. Pick two active projects with tests that run in a few minutes.
2. Turn on the usage guard if you want the usage trend: `unigent usage --install`.
3. Read the rule below. If you want other numbers, change them at the top of `scripts/trial_report.py` now, not after you have seen results.
4. Tell the orchestrator: "Run the plan-critic trial on `<project-a>` and `<project-b>` from today."

## During the two weeks

A task takes part when a wrong plan would cost more than about 30 minutes to redo: a data model, a shared API, or work across modules. Alternate between two kinds of brief:

| Turn | Level | Lines in the brief |
| --- | --- | --- |
| First, third, fifth … | L2 | `Helper: plan, because <reason>` |
| Second, fourth, sixth … | L1 | `Helper: none` and `Trial: control` |

- Do not choose the turn by how hard the task looks. That would spoil the comparison.
- When a later task repairs what an earlier one delivered, its brief says `Fixes: <task ID>`.
- High-risk plans go to you in both cases.

## What is recorded

| What | Where | Written by |
| --- | --- | --- |
| Helper, control and fixes | Ledger, `tags` row | `unigent dispatch` |
| Blocking issues, accepted issues, plan changed | Ledger, `critique` row, from the first line of the task's `critique.md` | The Stop hook |
| Start and finish | Ledger, `dispatched` and `finished` rows | `unigent dispatch` and the Stop hook |
| 5-hour and weekly usage in percent | `usage-log.csv` in your unigent home | Both, when the usage guard is on |

## Read the result

```
unigent trial-report --since 2027-01-04
```

| Line | Meaning |
| --- | --- |
| Critiques that changed it | A blocking issue was accepted and the plan changed |
| Time to done | Median time from the first dispatch to the last finish. It includes the time a task waited for your answer, and any follow-up on the same task |
| Owner questions per task | How often a task stopped to ask you |
| Rework within 7 days | Another task named this one in `Fixes`, within 7 days of its finish. The ledger does not know when you merged, so the count starts at the finish |
| Usage trend | First, last and highest reading. Other sessions and chat share the limits |

Run the report again a week after the last task, because rework can still come in until then.

## The rule

| Decision | When |
| --- | --- |
| `KEEP` | At least 1 in 3 critiques changed the plan, and the median task took at most 10 minutes longer than the control |
| `DROP` | Fewer than 1 in 6 critiques changed the plan |
| `OWNER` | Anything in between, fewer than 6 critiques, or too slow. Read the `critique.md` files and decide |
| `not enough data` | No task used the critic or was a control |

The report only advises. To drop the critic, stop using `Helper: plan`. Nothing needs to be uninstalled.
