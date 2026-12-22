# Handoff
Goal: ship the live board inside the plugin, matching the panel the owner approves.
Done: 0.3.0 to 0.3.3 (see git log), then the owner's fixes: boxed message field and alignment; block-letter banner with running version; `fold()` for you lines, older results and agent messages. Ported from the local copy as of 14:32.
Next: once the owner stops iterating, port the rest in one pass, then delete the local copy.
Not included (local copy, 14:36): `▸`/`▾` after project and needs names; blank lines around the expanded verbs, needs options and peek result; `▸ more` / `▾ less` wording; idle fold arrow moved in front; the "earlier" line combined into one `▸`/`▾` line.
How to verify: `claude plugin validate .`; `claude plugin test .`; `tsc -p panel` (only with `.claude-plugin/types/` present, otherwise it emits `.js` files next to the sources); `env -i HOME="$(mktemp -d)" PATH=/usr/bin:/bin:/opt/homebrew/bin bash tests/e2e.sh`
Decisions:
- The version is read from `$.plugin.root/.claude-plugin/plugin.json`, not through the local copy's `unigent($)` path, so it is the version actually loaded.
- Version stays 0.3.3: it has not been pushed (origin is at 0.3.1).
- Below about 40 columns the banner's second row (version and ▲ count) may wrap; left as in the source.
Not tested: real terminal drawing, Windows, Linux.
Open questions: the 14:36 changes.
