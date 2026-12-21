---
description: Answer a waiting task session with your own words
argument-hint: "<project> <your answer>"
allowed-tools: Bash
---
The first word of the arguments is the project, the rest is the owner's answer, passed on unchanged: $ARGUMENTS

Run `unigent reply <project> "<answer>"` (add `--context "<facts>"` only for facts you verified yourself, never to choose for the owner; add `--checks light` when the follow-up is a small edit that needs only a quick check) and report the result in one line.
