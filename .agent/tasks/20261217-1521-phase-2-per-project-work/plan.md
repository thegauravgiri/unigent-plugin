# Plan: per-project worktree setup and test baselines

Base: branch feature/attach-files-and-session-reuse (ff-merged), main is an ancestor.

## Shared formats (the part other tasks build on)

### Project config file (`key: value` lines, `#` comments, repeatable keys)
```
setup: npm ci            # run in order in each new task worktree
test: npx vitest run     # the baseline test command
runner: vitest           # pytest | vitest | jest | phpunit | pest | go | plain (default plain)
copy: config/test.json   # file copied from the main checkout into the worktree (optional)
copy-secrets: yes        # opt-in only; without it `copy:` refuses .env, *.pem, *.key, credentials*, secrets*
```
Two storage places, the owner chooses at onboarding:
- home (default): `$UNIGENT/projects/<project>.conf`
- project (shared with teammates): `.unigent/project.conf` committed in the repo. It is only read when the
  home file `projects/<project>.conf` holds the single line `store: project` (written by onboarding on the
  owner's choice), so a repo can never make dispatch run commands the owner did not accept. Home file with
  commands wins over repo file (a home file with `store: project` plus commands is invalid: commands ignored).
No conf, or an empty one = today's behaviour (nothing runs, nothing is added to the prompt).

### Baseline cache
`$UNIGENT/baselines/<project>/<commit-sha>.json`: `{commit, command, runner, exit, ids:[...], tail:[last 20 lines], recorded}`.
Keyed by the full base commit hash (dispatch writes it to `<task folder>/base-commit.txt`; sessions fall back to
`git merge-base HEAD <start>` then HEAD). Newest 20 kept per project. Output is scrubbed with hook.py's `scrub`.

## Code
- `scripts/projcfg.py` (stdlib, run with -I): `detect <path>` (proposal + notes), `show <project>`,
  `write <project> --store home|project [--setup C]... [--test C] [--runner R]`, `run-setup <project> <worktree> <log>`
  (timeout `UNIGENT_SETUP_TIMEOUT`, default 600 s per command; process group killed; log scrubbed; exit 0 always, prints
  `setup: ok|failed|timeout|skipped ...` one-line summary), `copy` logic inside run-setup, `extract <runner> <file>`,
  `baseline record|diff|status`. Runner extractors: pytest (`FAILED|ERROR id`), vitest/jest (`FAIL file > name`, `● name`),
  phpunit/pest (`N) Class::test`, `FAILED  Name`), go (`--- FAIL: Name`, `FAIL pkg`), plain (no ids; exit code + last lines).
- `scripts/baseline.sh` thin wrapper; `bin/unigent baseline ...` and `unigent project <show|path>` entry (add to the case list + help).
- `scripts/onboard.sh`: `--setup <project> [--store home|project] [--setup-cmd C]... [--test-cmd C] [--apply]`: prints the detected
  proposal (and editable-install notes); with `--apply` or a `y` on a terminal it writes; non-interactive without `--apply` only prints
  (same pattern as the base-branch proposal). `register()` prints the proposal after registering, never writes it.
- `scripts/dispatch.sh`: after the worktree exists and before `claude --bg`, run `projcfg.py run-setup` (fresh tasks only; `--dry-run`
  prints "setup: would run N command(s)"). Log goes to `$TASK_DIR/setup.log`. A failure never aborts: its summary is appended to
  the prompt ("Worktree setup failed at `X` (exit 1); log: ...; fix or work around it") and a ledger row `setup-failed` is written
  (counts and times only). When a test command is configured the prompt gets a baseline rule (record first if none cached, diff
  before writing the result, report only new failures; fallback runner explanation). Also writes `base-commit.txt`.
- Not touched: guard, hooks, registry columns (no registry change, so upgrades are trivially safe).

## Docs
README (section), docs/spec.md (new subsection under Dispatch), templates/orchestrator.md (onboarding proposal flow, `.worktreeinclude`
for placeholder config, never copy real `.env`), CHANGELOG Unreleased. `.worktreeinclude` documented only (link to Claude Code docs).

## Tests (tests/e2e.sh, fixture repos in the throwaway HOME)
detection per ecosystem (npm, pnpm, yarn, composer, uv, poetry, requirements + editable note, go, pytest/vitest/phpunit/pest runners);
onboard --setup proposes without writing, --apply writes home conf, `--store project` writes repo file and ignores it until `store: project`;
setup runs in the worktree (marker file), log written, secrets scrubbed; setup failure and timeout not fatal and reported in the prompt;
`copy: .env` refused by default, allowed with `copy-secrets: yes` (warning), `.env.example` allowed;
baseline record then diff reports only the new failure (pytest-style stub output and go style), record is not repeated for same commit,
new commit has no baseline; plain fallback; upgrade: project with no conf dispatches exactly as before (prompt unchanged, no setup line);
negative: previous release (commit 97d864c) has no `baseline` command / does not report the new failure, new code does.

## Time check
Full e2e suite in a throwaway HOME.

## Revision 1 (answers to round 1; all five blocking issues accepted)
1. Accepted. Setup has a TOTAL cap across all commands (`UNIGENT_SETUP_TIMEOUT`, default 240 s, so dispatch finishes inside a Bash tool call's limit). Each command gets the remaining time; on timeout the rest are skipped and the prompt tells the session to run them itself. Setup runs after the worktree exists; any failure path returns 0 and `drop_worktree` still covers a launch failure.
2. Accepted. Onboarding stores `store: project` and `sha256: <hash of .unigent/project.conf as confirmed>` in the home file. Dispatch reads the repo file from the main checkout (never a task branch), skips setup and prints "project.conf changed since you confirmed it; re-run unigent onboard --setup <p>" on a hash mismatch. `copy-secrets` is honoured only from the home file.
3. Accepted. Refused unless a home `copy-secrets: yes`: `.env*` (except .env.example/.sample/.template/.dist), `*.pem *.key *.p12 *.pfx *.keystore`, `id_rsa* id_ed25519*`, `.npmrc .netrc`, `credentials*`, `secrets*`. Paths must be relative, realpath inside the main checkout, no symlink leaving it. Tests: `.env.local`, `../x`, absolute path, escaping symlink.
4. Accepted. Commands run through `bash -c` (Git Bash on Windows); POSIX uses a new session and killpg, Windows uses `taskkill /T /F` then `proc.kill()`, all wrapped so the timeout path still returns 0.
5. Accepted. `baselines/` is added to `templates/home/gitignore` and to the sync_home upgrade path (an old home gets the line); upgrade check added.
6. Accepted. The setup note is appended to PROMPT after setup, before launch; the dry-run line prints before the dry-run exit. When dispatch makes no worktree (non-git project, or START empty so the session enters its own), setup is not run by dispatch: the prompt carries one line telling the session to run `unigent project show <p>` commands in its worktree. Stated as such in docs.
7. Accepted. No record when setup failed/timed out (dispatch writes `setup-status.txt`; record refuses), or when exit >= 2 with no ids; `--force` overrides. Cache written atomically (tmp + `os.link`/rename, first writer wins unless --force). Retention (newest 20) after a successful write.
8. Accepted. `scrub` is loaded by path with importlib; setup output is scrubbed line by line as it streams to setup.log; the prompt summary is scrubbed too.
9. Accepted. Negative tests use fixtures, not git history: with no baseline an identical failure is not "new" once recorded; a new failing test is "new" only with the baseline; no conf = prompt byte-identical to a run with the feature's files absent (compare two dry-run prompts).
10. Accepted. Project names validated (`^[a-z0-9][a-z0-9-]*$`). One entry `unigent project <detect|show|setup|baseline ...>`; `unigent baseline` is a short alias.
