---
description: Answer a waiting task session with your own words
argument-hint: "<project> <your answer>"
allowed-tools: Bash
---
The first word of the arguments is the project, the rest is the owner's answer, passed on unchanged: $ARGUMENTS

Run `"$(cat ~/.config/unigent/home)/scripts/reply.sh" <project> "<answer>"` and report the result in one line.
