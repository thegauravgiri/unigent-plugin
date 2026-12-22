# Critique, round 1 (independent verifier, frames at 44, 70 and 100 columns)
Verdict: fail. 58 tests passed. Real problems:
1. A question detail with 4 options and an approval line is taller than a short pane (42x14 draws 17 rows), so the tab row leaves view.
2. After clicking a tab and pressing another tab's letter, Enter presses the first tab instead of opening the row.
3. With the ring on `cleanup` or the clock, j/k moves the highlight but Enter runs that button. Two things look selected.
4. Options look like keys, but `a` opens Agents and `b` goes back.
5. Detail titles read `b: ← docs-site`.
6. Option labels are cut at 34 cells with free space beside them.
7. Names and questions are cut early: Questions at 44, the project column at 100.
8. `pause now?` stays armed after Esc.
9. `__init__.py` in a question draws as `init.py`; the owner may approve from this text.
10. `more ▸` reads as part of the last field.
Taste: 11. details repeat the title's facts; 12. unknown level is `-` in one tab and blank in another, `1-8 of 8` shows when everything fits, narrow WHEN mixes times and dates.
Not covered: the live terminal's own key, focus and colour handling.

## What was done (commit 1136464)
1 to 10 fixed, each function bug with a test. 11 fixed: details no longer repeat the title's project, status and event. 12: only the `-` level was changed. `1-8 of 8` stays, so the footer looks the same on every tab, and narrow WHEN keeps the time for today and the date for older rows. For 4 the options stay click targets, and Enter now moves to the answer field. The peek header's wrap, which was already on main, is fixed too.
