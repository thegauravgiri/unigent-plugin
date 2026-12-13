#!/usr/bin/env bash
# sync-groups.sh <group>|--all
# Copies a group's skills (groups/<g>/skills/<skill>/) into each member project's .claude/skills/ and
# .agents/skills/ (Antigravity), and, if the project has an AGENTS.md, inlines groups/<g>/CLAUDE.md into a
# marked block there. Synced copies are meant to be committed with the project, so a fresh clone has them;
# the owner commits them after a sync.
# Edit group assets only in unigent; never inside a project copy. Skips projects with a running session.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
[ $# -eq 1 ] || die "usage: sync-groups.sh <group>|--all"

sync_project() { # sync_project <name> <path> <group>
  local name=$1 p=$2 g=$3 src="$UNIGENT/groups/$3"
  if running_sessions | awk -F'\t' '{print $4}' | grep -qiF "$p"; then echo "skip $name: a session is running"; return; fi
  for dest in .claude/skills .agents/skills; do
    mkdir -p "$p/$dest"
    # remove skills we synced before (so deleted group skills disappear), then copy fresh
    if [ -f "$p/$dest/.unigent-synced" ]; then
      while read -r s; do if [ -n "$s" ]; then rm -rf "${p:?}/$dest/$s"; fi; done < "$p/$dest/.unigent-synced"
    fi
    : > "$p/$dest/.unigent-synced"
    if [ -d "$src/skills" ]; then
      for s in "$src"/skills/*/; do
        [ -d "$s" ] || continue
        s=$(basename "$s"); cp -R "$src/skills/$s" "$p/$dest/$s"; echo "$s" >> "$p/$dest/.unigent-synced"
      done
    fi
  done
  if [ -f "$p/AGENTS.md" ] && [ -f "$src/CLAUDE.md" ]; then
    pyx -I - "$p/AGENTS.md" "$src/CLAUDE.md" "$g" <<'PY'
import re, sys
agents, rules, g = sys.argv[1:]
a, r = open(agents).read(), open(rules).read().strip()
start, end = f"<!-- unigent:group:{g}:start -->", f"<!-- unigent:group:{g}:end -->"
block = f"{start}\n<!-- synced from unigent/groups/{g}/CLAUDE.md; edit it there -->\n{r}\n{end}"
pat = re.compile(re.escape(start) + ".*?" + re.escape(end), re.S)
a = pat.sub(lambda _: block, a) if pat.search(a) else a.rstrip() + "\n\n" + block + "\n"
open(agents, "w").write(a)
PY
  fi
  echo "synced group $g -> $name"
}

reg list | while IFS=$'\t' read -r NAME P _ _ _ G; do
  if [ "$G" = "-" ]; then continue; fi
  if [ "$1" != --all ] && [ "$1" != "$G" ]; then continue; fi
  sync_project "$NAME" "$P" "$G"
done
