# The panel type check, sourced by common.sh before the stubs hide the real claude.
# panel type check, before the stub hides the real claude. It fails, never skips, without its tools:
# Node.js (npx) on PATH and the plugin types that one `bin/unigent typecheck` from your own shell writes.
check "typecheck: panel has no type errors" 'bash $P/scripts/typecheck.sh'
planted=$(mktemp -d); cp -R "$P/panel" "$planted/"; cp -R "$P/.claude-plugin" "$planted/"
echo "export const planted: number = 'not a number'" > "$planted/panel/planted.ts"
check "typecheck: a planted type error fails" '! bash $P/scripts/typecheck.sh "$planted" > /tmp/tc 2>&1 && grep -q "planted.ts.*TS2322" /tmp/tc'
rm -rf "$planted"
