# Research brief (researcher, 2026-12-15) and lead's checks

FETCHED: page read. EXCERPT: search snippet only, unverified unless the lead checked it below.

## Researcher's findings

1. **Multi-agent evidence**
   - Anthropic multi-agent research system (Jun 13, 2025, FETCHED): 90.2% better than a single agent on an internal research eval; "most coding tasks involve fewer truly parallelizable tasks than research"; token use explains 80% of variance. https://www.anthropic.com/engineering/multi-agent-research-system
   - Anthropic harness design (Mar 24, 2026, FETCHED): "agents reliably skew positive when grading their own work"; a separate evaluator helps but "Claude is a poor QA agent" out of the box; gains plateau over iterations; solo run 20 min/$9 against full harness 6 h/$200, one task. https://www.anthropic.com/engineering/harness-design-long-running-apps
   - Huang et al. (Oct 2023, EXCERPT): self-correction without external feedback does not improve reasoning and can degrade it. https://arxiv.org/abs/2310.01798
   - Du et al. (May 2023, EXCERPT): debate helps; gains plateau at about 4 rounds (number unverified). https://arxiv.org/abs/2305.14325
   - Cemri et al., MAST (Mar 2025, EXCERPT): 14 failure modes in three categories, task verification among them. https://arxiv.org/abs/2503.13657
   - Cognition (Jun 12, 2025, EXCERPT, opinion): default to one agent with full context. https://cognition.ai/blog/dont-build-multi-agents
   - Self-preference in LLM judges (EXCERPT, unverified): arXiv 2601.22548, 2504.03846.
2. **Context and memory**: subagents return 1,000-2,000 token summaries; notes live outside the window (Sep 29, 2025, FETCHED, https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents). No official comparison of fresh and long-lived sessions found.
3. **Cost**: agents about 4x chat, multi-agent about 15x chat (research tasks); agent teams about 7x standard sessions in plan mode (https://code.claude.com/docs/en/costs).
4. **Claude Code**: plugin agents have the lowest precedence and ignore `hooks`, `mcpServers`, `permissionMode`; helper results arrive as a notification in a later turn; `notify_when_idle` gives one notice; slow message loops between sessions are not stopped and count toward usage; Stop hooks can block, Notification hooks cannot; auto mode blocks production deploys by default and allows pushes to the working repository.

Not found: critic false-positive rates on coding, official guidance on the number of critique rounds, hook behaviour specific to `claude --bg`, plan approval in unattended sessions.

## Lead's checks against the pages

- **Corrected**: the quote "The worktree's branch stays in the repository" applies to a worktree whose `.git` file is missing, not to every `claude rm`. Whether `claude rm` keeps the local branch is not stated.
- **Confirmed, was "not stated"**: once commits are "on a remote-tracking branch", `claude rm` stops refusing (errors page). So pushed but unmerged worktrees are removed by design.
- **New**: the Stop hook input has `background_tasks`, meant to tell "done" from "paused waiting for background work" (hooks page).
- **New**: `CLAUDE_CODE_FORK_SUBAGENT=0` lets Claude wait for a subagent inside the turn (sub-agents page).
- **New**: `idle_prompt` fires about 60 seconds after a turn ends (hooks page).
- **New**: a hook that returns `updatedInput` without `permissionDecision` can be denied in auto mode (hooks page). Seen 3 times in this task with the rtk hook.
- **New**: cache lifetime on a subscription within plan usage is one hour for the main conversation and five minutes for subagents (prompt-caching page).
- **New**: "multi-agent implementations typically use 3-10x more tokens than single-agent approaches for equivalent tasks"; planner, implementer, tester and reviewer roles "spent more tokens on coordination than on actual work"; the verification subagent "consistently works well across domains" (Jan 23, 2026, https://claude.com/blog/building-multi-agent-systems-when-and-how-to-use-them).
- The abstracts of 2310.01798 and 2503.13657 were read and support the claims above. The "about 4 rounds" figure is not in the 2305.14325 abstract, so the plan does not use it.

## Cost of the two helpers in this task

| Helper | Model | Tokens | Tool calls | Time |
| --- | --- | --- | --- | --- |
| Critic, round 1 (two documents) | Sonnet | 35,096 | 2 | 32 s |
| Researcher | Haiku | 93,252 | 22 | 113 s |

Further passages the plan relies on, read by the lead:

- Plan mode: "When the plan is ready, Claude presents it and asks how to proceed" (permission-modes page).
- "Your first message after a break longer than the cache lifetime misses the cache and reprocesses your full context" (costs page).
- `background_tasks` entries have a `type`, with values such as `shell` and `subagent` (hooks page).
- Notification types include `permission_prompt`, `idle_prompt`, `elicitation_dialog` and `elicitation_url_dialog` (hooks page).
- Fast message loops are throttled; slower ones "can exchange thousands of messages without a prompt from you" (cross-session messaging page).
- The "skew positive" passage is about subjective tasks such as design. It adds that agents "still sometimes exhibit poor judgment" on tasks with verifiable outcomes (harness design post).
- Agent teams "use approximately 7x more tokens than standard sessions when teammates run in plan mode" (costs page).

Critic, round 2 (Sonnet, documents and scripts): 54,037 tokens, 7 tool calls, 88 s.
