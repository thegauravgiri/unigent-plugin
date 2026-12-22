# Handoff
Goal: Animate the colours of the live panel's UNIGENT block-letter title.
Done:
- Wide terminal banner: two one-row Rasters, repainted by $.ui.blit every 150 ms (about 6.7 steps a second). Nothing is redrawn.
- Patterns in order: rainbow, sunset, ocean, neon, aurora. 48 steps each (7.2 s), the last 10 fading into the next; a colour slides once around in 36 steps (5.4 s).
- The timer is cancelled on ui.close, when the pane is gone or behind another tab, when the terminal is blurred, when a repaint is refused (not mounted), in the peek view and in a narrow panel. Where focus is 'unknown' it rests after 5 minutes without a key, click or scroll in the panel.
- It starts again on a redraw, on focus returning, or on the 6 s poll (so a re-shown tab can take up to 6 s).
- UNIGENT_TITLE_ANIMATE=0 (also off, false): the previous still rainbow.
- Merged origin/main (already up to date), then the checks above.
Next: owner watches it live.
Files touched: see result.md.
How to verify: `claude plugin test .`; negatives are in panel/tests/title.test.tsx (frames differ and rows do not, unmount clears the timer, hidden/blurred/idle, animation off).
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- Raster plus blit rather than state writes: a state write redraws the whole pane, which could disturb the answer field.
- Raster has no bold, so the moving title is not bold; half blocks should look the same.
- Other surfaces (desktop, IDE) and the compact title stay static.
- "Closed" is tested as unmount (refused repaint) and as an empty pane list: the test kit cannot raise ui.close, so that one hook has no test of its own.
Limits:
- Not tried in a real running panel; `tsc -p panel` not run (tsc is not installed).
- Pattern order, timing and palettes are constants in panel/model.ts.
- CHANGELOG and version untouched (not a release).
- `claude plugin validate .` reports a missing LICENSE and icon for directory submission; both predate this task.
Open questions:
- none
