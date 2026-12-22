# Task result
Status: done
Summary: The wide UNIGENT title now slides through rainbow, sunset, ocean, neon and aurora (a colour step every 150 ms, 7.2 s a pattern with a 1.5 s fade, 36 s for all five), repainting only the title; UNIGENT_TITLE_ANIMATE=0 keeps the still rainbow. It is not yet tried in a real terminal.
Evidence: `claude plugin test .`: 100 pass, 0 fail. `tests/e2e.sh` in a throwaway HOME: 474 passed, 0 failed; `bash -n` ok.
Files changed: panel/register.tsx, panel/model.ts, panel/tests/title.test.tsx (new), panel/tests/draw.ts, panel/tests/render.test.tsx, README.md, .agent/tasks/20261222-2342-make-the-unigent-block-l/
Branch: dev
Open questions: none
Next step: Open the panel with this checkout in a terminal and watch the title, including after switching window focus.
Lesson candidate: Claude Code mods can animate without redraws: a keyed Raster repainted by $.ui.blit, with terminal focus read from engine state `focus`.
