# Handoff
Goal: Stop dispatch printing "No such file or directory" when session-reuse, reuse-idle-minutes or usage-mode files are absent.
Done: swapped redirect order in scripts/lib.sh (2 functions) and scripts/dispatch.sh:154; added e2e check "reuse: absent setting files print nothing on stderr" (dry-run dispatch, usage-mode temporarily moved away).
Next: owner review; push only on request.
Files touched: scripts/lib.sh, scripts/dispatch.sh, tests/e2e.sh
How to verify: `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`. Negative: stash the scripts/ changes and the new check FAILs (done).
Decisions: grep found the same pattern only at dispatch.sh:154; fixed it too. The suite prints no summary line, so I counted PASS lines (311).
Open questions: none
