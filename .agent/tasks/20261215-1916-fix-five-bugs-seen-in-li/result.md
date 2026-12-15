# Task result
Status: done
Summary: All five bugs fixed, one commit each, each check seen failing first. Suite: 178 passed, 0 failed (was 131).
Evidence: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh` -> `== 178 passed, 0 failed`; bash -n and py_compile clean.
 1 base branch: PASS ahead-of-origin warning; settings baseRef=head; prompt carries the is-ancestor check; check fails on a branch cut from origin and passes on one cut from local main; negative up-to-date repo dispatches with no warning.
 2 questions: PASS done result not listed (state done and live-idle); needs-input with Question listed; needs-input without Question shows summary; hook silent for done.
 3 usage: PASS reset years ahead, past, missing, percent>100, missing timestamp -> unknown; valid snapshot shown (negative); stale -> "unknown (snapshot from <time>, stale)"; 8-day edge valid; README documents --install. Existing "usage tap" check updated: it used resets_at=9999999999, the exact impossible value.
 4 L0 model: PASS Live change: yes, ssh, deploy, migrat, production -> sonnet/medium; plain and unedited template -> haiku/low (negative); --model and --effort override; L1 unchanged.
 5 pause: PASS pause -> registry paused + time + ledger row; status keeps paused (stopped and unlisted); paused takes no cap slot and does not make its project busy (negative: working one still does); cleanup keeps it; resume after pause works and clears Paused.
 Extra, requested by the orchestrator: suite exports UNIGENT_NOTIFY=off, stubs osascript/notify-send/powershell and asserts no call (2 checks).
Files changed: scripts/{dispatch,lib,questions,usage,pause,status,cleanup,reply,reg}.*, scripts/hooks/hook.py, bin/unigent, templates/{orchestrator,home/registry}.md, tests/e2e.sh, README.md, CHANGELOG.md
Branch: fix/five-live-bugs
Open questions: (1) This worktree was itself cut from origin/main (bug 1 in action); I reset it to local main before editing. The baseRef=head setting is applied from the next dispatch. (2) New registry column "Paused": existing registries gain it on the next write. (3) A plain waiting message with no Status line now shows as "is waiting" instead of "asks".
Next step: review fix/five-live-bugs; push and release only when you ask.
Lesson candidate: A fix for "wrong base branch" needs a check the session itself runs (`git merge-base --is-ancestor <default> HEAD`); settings alone are not verifiable from a stub.
