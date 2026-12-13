---
description: Set up unigent on this machine (private home folder, links to the plugin, scan roots)
argument-hint: "[home folder, default ~/unigent] [--roots <projects folder>]"
allowed-tools: Bash
---
Run `${CLAUDE_PLUGIN_ROOT}/scripts/setup.sh $ARGUMENTS` and show the output. If it says a folder is a real folder from an older layout, explain that and stop. When it succeeds, tell the owner to open the orchestrator with the `start.sh` path it printed and accept the trust prompt there, then run `/unigent:onboard` from that session.
