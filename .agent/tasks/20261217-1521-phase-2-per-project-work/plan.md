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
