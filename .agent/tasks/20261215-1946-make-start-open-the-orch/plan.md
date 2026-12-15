Plan: in scripts/start.sh, before `claude --continue`, read `claude agents --json --all`; a python helper picks
kind=background rows whose resolved cwd equals the home folder (most recent startedAt) and execs `claude attach <id>`.
Any failure/empty/invalid JSON -> `claude --continue`. --new unchanged. Tests in tests/e2e.sh with the stub.
