# Plan
1. model.ts: pure title colours (original rainbow for off; five sliding, cross-fading patterns) and Raster cell encoding.
2. register.tsx: wide terminal banner becomes two one-row Rasters; a $.clock.every(150) tick repaints them with $.ui.blit (no redraw). Stop on ui.close, pane gone/hidden, terminal blurred, blit refused, or idle when focus is unknown. UNIGENT_TITLE_ANIMATE=0 keeps the static Text title.
3. Tests in panel/tests/title.test.tsx; draw.ts learns Raster. README line.
4. claude plugin test . ; merge origin/main; result, handoff, commit. No push.
