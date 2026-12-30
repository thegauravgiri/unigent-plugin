# Task brief
Project: unigent-plugin
Goal: Let a project's guide be `CLAUDE.local.md` (git-ignored) instead of a committed CLAUDE.md or AGENTS.md. Today `has_rules` in scripts/lib.sh accepts only CLAUDE.md or AGENTS.md, so a project whose owner keeps everything out of git (a Records local project) cannot be activated or dispatched. Accept CLAUDE.local.md at the project root (and the workspace parent, as today) in has_rules and everywhere else that looks for the rules file (onboard --activate, dispatch, discover's rules column, status). Make sure task sessions in a worktree under the project still load it (Claude Code loads ancestor CLAUDE.local.md files; verify with the worktree layout unigent uses) and that `--bootstrap` can be told to write CLAUDE.local.md (for example `--bootstrap --local`, or automatically for a Records local project), never committed. Update the spec, README and the orchestrator rules text (Onboarding, "dormant" handling).
Read first: CLAUDE.md, docs/spec.md (onboarding, records-local), scripts/lib.sh has_rules, scripts/onboard.sh, scripts/dispatch.sh, tests/e2e.sh.
Done when: e2e tests cover a project with only CLAUDE.local.md (activate, dispatch, a worktree session sees it) and a project with none (still refused); the full e2e suite passes.
Helper: none
Estimate: L1, about 30 minutes.
Fixes: none
Trial: none
Proof: none
Live change: no
Time check: the full e2e suite
Out of bounds: no change to the owner's home files; no push; no AI attribution.
Needs owner approval for: push, deploy, delete
Final message: use the task result format
