# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Indent the agent rows inside an expanded project in the Projects tab so the group reads as a tree.
Done when:
- The agent rows (lead, designer, builder, verifier...) start a few columns further right than their project row, with tree connectors (├─ for each child, └─ for the last) in a dim colour, for example:
    ● ▾ shop-api            running  4 agents · 2 working   4m
        ├─ ● lead           working  Time the sample…       4m
        ├─ ✓ designer       done     Draft two layouts…    49m
        └─ · verifier       idle     Check the sample…     11m
  The STATE, NOTE and AGE columns stay aligned with the project rows; the name column absorbs the indent.
- Negative test: at 44 columns an expanded group still does not wrap, and the tab row stays at the bottom.
- claude plugin test . passes; update the expanded-frame test. Put the new 70-column expanded frame in result.md.
Context: Same branch, feature/live-board-width; continue in this session.
Read first: this task's handoff.md
Tools: claude plugin test ., git
Helper: none, because this is a small layout change
Fixes: none
Trial: none
Checks: light
Live change: no
Time check: none
Out of bounds: anything under ~/.claude; main; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
