# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Make the UNIGENT block-letter title in the live panel animate: its colours flow through changing colour patterns over time, instead of staying a fixed left-to-right rainbow.
Done when:
- The title colours shift smoothly, for example a rainbow gradient sliding across the letters, and from time to time move on to other patterns: sunset, ocean, neon, aurora. The look is lively but not flashing: about 4 to 10 colour steps a second, and a full pattern cycle of several seconds. Name the patterns and the timing in the result.
- Only the title redraws on each tick, not the whole panel. Lists, selection, typing in the answer box and clicks are not slowed or reset by the animation.
- The animation stops when the panel is closed or hidden and when the terminal is not focused, if the API allows; otherwise when idle for a while. It never keeps a timer running after the panel is gone.
- There is a way to turn it off (a setting or env var, for example UNIGENT_TITLE_ANIMATE=0) that falls back to the static rainbow; the compact title in a narrow panel can stay static.
- Negative tests: render tests show two different frames give different title colours and identical list rows; a test confirms the timer is cleared when the panel unmounts; with animation off the title is the static rainbow.
- `claude plugin test .` passes.
- Branch: work on `dev` if the shared-branch option from task 20261222-2212 is in place for this project; otherwise a new branch from dev. No push.
Context: The rainbow title lives in panel/register.tsx (BANNER and the title rendering). The owner tested the redesigned panel in a real terminal; contrast of highlight colours was fixed at #262b36. Keep that.
Read first: the project's CLAUDE.md, panel/register.tsx title code
Tools: claude plugin test ., git
Helper: none
Fixes: none
Trial: none
Checks: full
Live change: no
Time check: none
Out of bounds: layout, lists, tabs; anything under ~/.claude; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
