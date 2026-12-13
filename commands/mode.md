---
description: Show or set the usage mode (green, amber, red, freeze)
argument-hint: "[green | amber | red | freeze]"
allowed-tools: Bash
---
The usage mode file is `$(cat ~/.config/unigent/home)/usage-mode`. If no argument was given, print its value and what it allows. Otherwise the owner is setting it: write exactly one of green, amber, red or freeze (argument: $ARGUMENTS) and confirm.
- green: up to L3 with approval. amber: L0-L1, no parallel sessions. red: queue everything new. freeze: dispatch nothing.
