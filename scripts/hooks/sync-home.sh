#!/usr/bin/env bash
# SessionStart: keep the unigent home in step with the plugin (see sync_home.py). Never fails.
. "$(dirname "$0")/../py.sh"
pyx -I "$(dirname "$0")/../sync_home.py" || true
