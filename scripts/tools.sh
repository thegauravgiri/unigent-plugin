#!/usr/bin/env bash
# tools.sh — the agent tools unigent can run tasks on, whether each is installed, and what each cannot do.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
for t in $TOOLS; do
  if adapter "$t" available; then echo "$t: installed"; else echo "$t: not available on this machine"; fi
  adapter "$t" capabilities | sed 's/^/  /'
done
