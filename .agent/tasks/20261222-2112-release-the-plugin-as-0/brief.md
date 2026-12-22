# Task brief
Project: unigent-plugin
Path: /Users/gauravgiri/Developer/unigent-plugin
Goal: Release the plugin as 0.3.4: bump the version everywhere the repo's release rules say, and add a changelog entry for the live board work now on main.
Done when:
- Every place that holds the version says 0.3.4: .claude-plugin/plugin.json and any others the repo's release rules or earlier release commits touch. See 9250b39 (release 0.3.3) and a38de5d (release 0.3.2) for the pattern. A grep for 0.3.3 finds no leftover version strings, except history in CHANGELOG.md.
- CHANGELOG.md has a 0.3.4 entry dated 2026-12-22, written from the merged commits since 0.3.3:
  - padding, and the 100-column dock request
  - the live board as aligned lists, with selection and Enter/Esc
  - the tab row pinned to the bottom; tabs are now Projects, Ledger, Queue and Questions (Agents and Registry removed)
  - projects fold out into an indented agent tree
  - a readable dark highlight
  - the old unigent-board local plugin is no longer needed
  Keep the existing entries' style.
- claude plugin validate . and claude plugin test . pass.
- On a new branch from origin/main (main = 29f5c77), with one release commit. If the repo makes release tags, prepare the tag command in handoff.md but do not create or push the tag. No push.
Context: The owner merged feature/live-board-width into main and pushed it.
Read first: the project's CLAUDE.md, README.md, CHANGELOG.md
Tools: claude plugin validate ., claude plugin test ., git
Helper: none, because this is a version bump
Fixes: none
Trial: none
Checks: light
Live change: no
Time check: none
Out of bounds: code changes; main directly; anything under ~/.claude; tags; no push
Needs owner approval for: push, deploy, delete, production changes
Final message: use the task result format
