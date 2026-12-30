# Task result
Status: done
Summary: Proof of output is built as proposed: a task with visible output captures it once, you get a screenshot PDF locally, and `unigent pr` posts GIFs on the pull request; backend-only tasks get nothing. It is already live on this machine through dev mode, and the uploads to GitHub, Azure DevOps and GitLab have only run against stubs.
Evidence: full e2e in a throwaway HOME, 589 passed, 0 failed (555 before, 34 new); origin/main merged (already up to date). PDF and GIF also built with real Chrome and ffmpeg.
Files changed: scripts/proof.py (new), scripts/{dispatch,pr,cleanup,lib}.sh, scripts/{pr,questions,reg}.py, scripts/hooks/{hook,guard}.py, bin/unigent, templates, commands/pr.md, README.md, docs, tests/e2e.sh
Branch: dev
Verify: cat .agent/tasks/20261228-1146-research-and-propose-pla/proof/cli-output.txt (in the dev worktree) - the new `pr --dry-run` lines listing what would be uploaded and the PDF that stays local
Open questions: none
Next step: try one `unigent pr` with a capture on a private repository before releasing.
Lesson candidate: in dev mode, uncommitted edits in the plugin's shared worktree are live for every dispatch; say so when changing dispatch or hooks.
