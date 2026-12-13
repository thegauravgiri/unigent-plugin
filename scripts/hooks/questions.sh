#!/usr/bin/env bash
# UserPromptSubmit: task questions into the orchestrator session (silent elsewhere). Never fails the turn.
. "$(dirname "$0")/../py.sh"
pyx -I "$(dirname "$0")/../questions.py" --hook || true
