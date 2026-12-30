# Plan
1. attachAgent: in background mode call openHere at once (no confirm banner); normal terminal unchanged.
2. openHere: in background mode, a rejection or an exit other than 0/130 shows the switch banner with the reason.
3. Tests in panel/tests/home.test.tsx; README "Live board" wording.
4. typecheck, panel tests, e2e; merge origin/main; result and handoff; commit.
