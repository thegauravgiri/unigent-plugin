Blocking: 5 · accepted: 5 · plan changed: yes
Round 1 (verifier, plan mode), all answered in plan.md "Revision 1":
1. Setup could outlast the Bash tool and leave a half-built dispatch -> accepted: 240 s total cap, rest skipped and handed to the session.
2. `store: project` let later commits change the commands -> accepted: sha256 pin of the confirmed file, read from the main checkout, copy-secrets only from the home file.
3. Secret denylist too narrow, no path confinement -> accepted: wider denylist, relative realpath inside checkout, symlink escape refused, negative tests.
4. killpg/start_new_session missing on Windows -> accepted: bash -c, taskkill/proc.kill fallback, always exit 0.
5. New `baselines/` could be committed to an existing home's git -> accepted: gitignore template plus sync_home upgrade path and a test.
Non-blocking 6-10 also accepted (prompt appended after setup, no record after failed setup, importlib scrub with streaming, fixture-based negative tests, name validation, single `unigent project` entry).
Round 2: no blocking issues. Notes for the build: hash the working-tree project.conf consistently; test sync_home on an old-home fixture.
