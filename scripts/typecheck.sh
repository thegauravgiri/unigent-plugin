#!/usr/bin/env bash
# unigent typecheck [plugin-dir]: type-check the live panel (tsc -p panel). Needs Node.js (npx) and, to write
# or refresh the plugin types, a logged-in `claude`. Needs no unigent home, so it does not source lib.sh.
set -euo pipefail
die() { echo "unigent typecheck: $*" >&2; exit 1; }
TSC=5.9.3   # pinned, so every machine judges the same code the same way
DIR="$(cd "${1:-$(dirname "${BASH_SOURCE[0]}")/..}" && pwd -P)"
TYPES="$DIR/.claude-plugin/types/claude-code/index.d.ts"
[ -f "$DIR/panel/tsconfig.json" ] || die "no panel/tsconfig.json in $DIR"

# Claude Code writes the plugin API types when it loads a plugin from a folder; no command only writes them.
# Loading it once and running /unigent (which the plugin answers itself, with no model call) is enough.
have=$(sed -n '1s/.*Claude Code \([0-9][0-9.]*[0-9]\).*/\1/p' "$TYPES" 2>/dev/null || true)
now=$(claude --version 2>/dev/null | awk '{print $1}' || true)
if [ ! -f "$TYPES" ] || { [ -n "$now" ] && [ "$have" != "$now" ]; }; then
  if command -v claude >/dev/null 2>&1; then
    empty=$(mktemp -d)
    plugin=$DIR; command -v cygpath >/dev/null 2>&1 && plugin=$(cygpath -m "$DIR")
    (cd "$empty" && env -u CLAUDE_CODE_PLUGIN_DIRS UNIGENT_HOME="$empty/no-home" \
      claude --setting-sources "" --plugin-dir "$plugin" --no-session-persistence -p /unigent </dev/null >/dev/null 2>&1) || true
    rm -rf "$empty"
  fi
fi
[ -f "$TYPES" ] || die "the Claude Code plugin types are missing. Run 'bin/unigent typecheck' once from your own shell (your real HOME, claude logged in); it writes them to .claude-plugin/types/"

command -v npx >/dev/null 2>&1 || die "needs Node.js (npx) on PATH"
cd "$DIR"
npx -y -p "typescript@$TSC" tsc -p panel
echo "typecheck: ok (TypeScript $TSC, plugin types from Claude Code $(sed -n '1s/.*Claude Code \([0-9][0-9.]*[0-9]\).*/\1/p' "$TYPES"))"
