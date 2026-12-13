#!/usr/bin/env bash
# unigent usage [--mode|--json|--install|--uninstall]
set -euo pipefail
. "$(dirname "$0")/py.sh"
exec $UNIGENT_PY -I "$(dirname "$0")/usage.py" "$@"
