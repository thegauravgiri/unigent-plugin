# Task brief
Project: unigent-plugin
Path: <repo>
Goal: A new release of unigent, prepared locally and ready to push, containing the work on the local dev branch.
Owner's words: "i think we should push the new changes into the unigent with new release because the latest changes is working correctly. proceed with this"
Facts: origin/main is at Release 0.3.5 (23 Dec). Local dev is 25 commits ahead (latest 9cba19a) and is the checkout this Mac runs now, so do not switch or rewrite that worktree while other sessions use it. Branch docs/panel-plugin-collision has 2 more commits: report what they are, include only if clearly part of this release.
Done when:
- Version and changelog follow how earlier releases were made in this repo (read the 0.3.4 and 0.3.5 release commits); pick the version number by that convention and say why.
- The test suite passes on the release commit.
- Before anything is published: check every file and commit message that would go out for client names, personal data, tokens, local paths of the owner's projects, and internal plans or research that should not be public (say whether the GitHub repo is public). Report each hit; remove only from new content, never rewrite history without asking.
- Local main holds the release (fast-forward or the repo's usual merge) and the tag exists locally if earlier releases were tagged.
- Result gives the exact single command the owner runs to push it (gh account thegauravgiri).
Fixes: none
Proof: none
Checks: full
Live change: no
Out of bounds: push, publish, creating a GitHub release, rewriting history, deleting branches, deploy.
Needs owner approval for: push, publish, delete
Final message: use the task result format.
