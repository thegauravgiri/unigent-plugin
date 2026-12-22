# Plan
- Types: scripts/typecheck.sh (`unigent typecheck`): have Claude Code write the plugin types by loading this folder once
  (`claude --plugin-dir . -p /unigent`, no model call), then `npx -p typescript@5.9.3 tsc -p panel`. e2e runs it, plus a planted error.
- panel/tsconfig.json sets jsx; `$: any` -> `EngineInterface`; declare Uint8Array.toBase64; fix test stubs.
- Clash: rename pane to `unigent-live`; warn when ui.open / command.register is refused (engine names the holder), and when
  the old local copy `unigent-board` is loaded; path and removal from `claude plugin list --json`.
- Tests: panel/tests/clash.test.tsx (with and without a fake second plugin). README.
