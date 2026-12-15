# Proposed patterns

Lessons from task sessions on 14 and 15 December 2026, ready for the owner to review. Nothing reads this file. To use a pattern, copy it into `knowledge/patterns/` in your unigent home and name it in the briefs it applies to.

## Streaming logs: run them with `rtk bypass`

**When**: a command that never ends by itself, such as `wrangler tail` or `tail -f`, on a machine with the `rtk` hook.

**Do**: run `rtk bypass <command>`, send the output to a file, and stop the command after a fixed time.

**Why**: `rtk` condenses output after it has read it, so live output arrives late or not at all.

**Evidence**: `wrangler tail` showed nothing while requests were arriving.

## Slow media work: time a short sample first

**When**: video or image work on large files, or any loop over frames.

**Do**:

- Time the step on a few seconds of material and work out the full duration before starting it.
- Prefer one `ffmpeg` pass with filters to a script that handles single frames.
- Run one heavy render at a time.

**Why**: parallel renders compete for the same processor, and the time budget runs out with nothing finished.

**Evidence**: three parallel per-frame Python renders of 4K HDR video would have taken hours. One `ffmpeg` pass took 4 to 6 minutes per version.

## Browser tests: affected tests first, the full suite once

**When**: a project whose browser suite takes more than a few minutes.

**Do**:

- Run only the tests for the changed screens while working.
- Run the full suite once, at the end.
- If the full suite needs most of the time budget, say so in the brief's `Time check` line and dispatch with a larger `--budget`.

**Why**: the watchdog stops a session that works past its budget.

**Evidence**: a session spent its 30 minutes on repeated full runs and was stopped.

## The `rtk` hook in auto mode: expect repeated calls

**When**: task sessions run in auto mode on a machine with the `rtk` hook.

**Do**: either turn the hook off for a week of task sessions and compare, or accept the cost. This is a setting on your machine, so unigent does not change it.

**Why**: the hook rewrites a command after auto mode has reviewed it. Claude Code can then deny the call, and the session has to send it again ([hooks documentation](https://code.claude.com/docs/en/hooks)).

**Evidence**: the session that planned this work lost a turn this way several times.
