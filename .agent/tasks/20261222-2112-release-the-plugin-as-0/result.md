Status: done
Summary: Released 0.3.4 on chore/release-0-3-4 from origin/main (29f5c77): plugin.json and the panel test fixtures now say 0.3.4, and CHANGELOG has a 0.3.4 entry dated 2026-12-22. One release commit, not pushed, no tag.
Evidence: claude plugin validate . passed with one pre-existing warning (ICON_MISSING, unchanged); claude plugin test . 78 pass, 0 fail; git grep for 0.3.3 outside CHANGELOG and task records finds nothing; bin/unigent version prints 0.3.4.
Files changed: .claude-plugin/plugin.json, CHANGELOG.md, panel/tests/fixtures.ts, panel/tests/render.test.tsx, .agent/tasks/20261222-2112-release-the-plugin-as-0/ (brief.md, plan.md, branch.txt, result.md, handoff.md)
Branch: chore/release-0-3-4
Open questions: none
Next step: Review the release commit; if you want a tag, run the command in handoff.md (not run, nothing pushed).
Live change: no
Lesson candidate: After a version bump, grep the whole repo for the old version: panel test fixtures hold their own copies, not only plugin.json.
