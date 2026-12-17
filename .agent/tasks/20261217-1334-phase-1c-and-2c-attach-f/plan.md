# Plan
1. dispatch.sh: `--attach <file>` (repeatable): validate (exists, regular file, size <= UNIGENT_ATTACH_MAX_MB, default 25) before anything is written; copy into task folder context/ at launch; append an "Attached files" list to the session prompt and the brief copy. Dry-run lists them.
2. Reuse: lib.sh `reuse_setting` (home files `session-reuse` on|off default on, `reuse-idle-minutes` default 5) and `idle_done_session`. In dispatch: fresh task, project session is done (result.md Status: done), live idle process, not paused/working/blocked. Fixes == that task -> RESUME=1 (existing in-place path). Else idle >= N min (transcript mtime) -> stop it (transcript kept), start new, ledger `reused`. Idle < N -> queue "project busy".
3. Tests in tests/e2e.sh; negative test against previous code via git archive.
4. Docs: orchestrator.md rules (attachments, waiting, ambiguous UI, registry targets), README, spec, CHANGELOG Unreleased.
