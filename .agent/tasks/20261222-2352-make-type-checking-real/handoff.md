# Handoff
Goal: Make the panel's type check real and stop another plugin from silently taking the panel's place.
Done:
- `bin/unigent typecheck` (scripts/typecheck.sh): writes the plugin types if missing or from another Claude Code version, then pinned `npx typescript@5.9.3 tsc -p panel`. Zero errors.
- e2e runs it plus a planted-error check; README and CLAUDE.md say how.
- panel/tsconfig.json sets jsx; all 50 `$: any` are now `EngineInterface`; `Uint8Array.toBase64` declared in panel/types/runtime.d.ts; two test stubs completed.
- Pane id is now `unigent-live`. One-line warning (transcript + toast) with the other plugin's name, path and removal.
- Merged origin/main (already up to date).
Next: owner watches it live; release when wanted (CHANGELOG and version untouched).
Files touched: see result.md.
How to verify: `bin/unigent typecheck`, `claude plugin test .`, e2e (header of tests/e2e.sh). Negatives: e2e "a planted type error fails"; panel/tests/clash.test.tsx "no other plugin: no warning".
Deploy (live changes only): not a live change.
How to check the live app (live changes only): not a live change.
Decisions:
- Renamed the pane: the old board hooks every Pane render and matches the id `unigent-board`, so it could draw over ours without holding the pane, which no API reports. Safe for users: dock width is not per id, and a pane left from before a reload is closed at session start. Only cost: the 110-column auto-open floor for "once opened" starts over, so below 144 columns the first session needs one `/unigent`.
- Detection uses the engine's refusals, which name the other plugin: `pane "X" is held by Y: …` and `the plugin Y registered it already`; path comes from `claude plugin list --json`. Both message shapes are matched by text, so a Claude Code wording change would silence them.
- The `/unigent` refusal matters: with the old copy loading first, our session.start used to throw there and the board never opened.
- Type setup loads the folder once with `claude -p /unigent` (no command only writes types). It did not write them in a fresh throwaway HOME, so e2e needs one `unigent typecheck` from a real shell first; it fails, never skips.
- Verified on the real engine (2.1.355) with a fake holder and a copy of the old board (the latter with the old-copy check awaited, because `-p` exits before the background check).
Limits:
- A plugin that only draws over `unigent-live` without holding it is not detected.
- A `--plugin-dir` plugin may not show in `claude plugin list`; the line then says path unknown.
- Not tried in an interactive terminal panel. npx needs network or a cached TypeScript.
- The test kit does not enforce pane ownership; clash.test.tsx mimics the engine's refusal.
Open questions:
- none
