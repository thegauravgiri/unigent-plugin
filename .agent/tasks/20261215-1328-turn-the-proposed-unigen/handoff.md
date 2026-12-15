# Handoff
Goal: A reviewed, research-backed plan for role-based work in unigent projects.
Done: draft, research brief, two critique rounds, final plan, reproductions of the observed failures.
Next: the owner answers the five open decisions; then dispatch Phase 1 tasks 1, 2 and 3 at L1, one at a time.
Files touched: docs/workflows-draft.md, docs/workflows.md, this task folder. Nothing in scripts/, hooks/ or bin/.
How to verify: `git diff --stat main...docs/workflow-plan` lists only docs/ and .agent/. Negative test: search docs/workflows.md for statements about Claude Code or Anthropic; each has a source number, is marked "assumed (untested)", or reports something observed in this task.
Decisions:
- One helper at L2, because the spec caps it there and the plan critic is unproven on coding work.
- The deploy check stays in Phase 1 although the critic wanted it later, because the missing check caused an outage.
- `CLAUDE_CODE_FORK_SUBAGENT=0` is only a fallback: the live sample showed the `background_tasks` field is enough.
Open questions: whether idle_prompt fires in background sessions; why idle notices repeat; whether `claude rm` also deletes the local branch. This task was relaunched at 13:40 with the same brief; the reason is not known.

Placeholders only: never credentials, tokens or client data (use YOUR_API_KEY).
