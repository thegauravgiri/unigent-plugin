---
description: Show queued work and dispatch it if the owner says so
argument-hint: "[dispatch]"
allowed-tools: Bash
---
Show `$(cat ~/.config/unigent/home)/queue.md`. If the owner's argument is "dispatch" ($ARGUMENTS), dispatch each queued brief with `scripts/dispatch.sh` from the home folder in order while the mode and caps allow, removing each row once it is dispatched.
