# Task brief
Project: <name>
Path: <absolute path>
Goal: <one sentence>
Done when: <checkable criteria, including one negative test; for a bug fix, reproduce the failing case first and rerun it after>
Context: <files, issues, constraints>
Read first: the project's CLAUDE.md and <pattern file names; dispatch copies them to the task folder's context/>
Tools: <tools or commands the task needs>
Helper: none | plan | diff | research, because <one line; anything but none needs L2>
Fixes: none | <task ID of the earlier task this one repairs>
Trial: none | control <only during the plan-critic trial>
Proof: auto | screenshots | video | none <default auto: a change a person can see is captured once for review; screenshots or video asks for it by name; none skips it>
Checks: full | light <default full; light only for a small, low-risk change: the session then runs a build or syntax check plus one targeted check, not full screenshot, Lighthouse or regeneration suites>
Live change: no | yes <if yes, handoff.md needs the deploy steps and how to check the app; the session answers: does it take effect on the first deploy with no manual steps (caches, migrations, settings)?>
Time check: <the slowest step and how to time a small sample of it first, or none>
Out of bounds: <what not to touch>
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
