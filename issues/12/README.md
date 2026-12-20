# Issue #12: Add copy-only Put for staged files

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Native ID: `7034683207`
- State: `closed` (state_reason: completed)
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T18:58:31Z` | Updated: `2026-12-16T01:44:17Z` | Closed: 2026-12-16T01:44:17Z
- Labels: [enhancement](../../labels/13367224823.json)
- Milestone: _null_

## Body

##### Reported

Add a terminal Put command for a shelf of up to 20 files. Users need to copy one entry, choose a subset by number, combine comma-separated numbers and ranges, or put the whole shelf. Named folders and ZIP archives are possible group outputs.

##### Symptom

CLI users can stage and list files, but exporting the staged copies currently requires a drag from the GUI.

##### Reason

`Sources/PorosCore/Protocol.swift:22` has no export operation. The descriptors returned by `list` contain a UUID, name, size, and staging method. The CLI has no way to release selected snapshots into a destination directory.

##### Kind

Feature. Priority P1 because Put completes the terminal yank-and-put workflow.

##### User story

As a terminal user, I want to copy selected Poros snapshots into my working directory so I can reuse the shelf without leaving the terminal.

##### Acceptance criteria

- Add `poros put` with an explicit selection. Support 1-based numbers, comma-separated combinations, inclusive ranges such as `1,3,6...9`, stable UUIDs, and `--all`. Resolve selection against one shelf snapshot and reject invalid selectors before writing.
- Provide a numbered human-readable list. Preserve the existing list formats and UUIDs for scripts and picker integrations.
- Default to the working directory and accept `--to DIR`. Copy staged content and retain shelf entries.
- Reject existing destinations and conflicting basenames before copying. Prevent replacement if a conflict arises during publication. Report completed files if a partial write occurs.
- Verify one, several, and all 20 items, duplicate filenames, unusual names, and a destination failure. Verify snapshot access during concurrent shelf changes and document the explicit CLI release alongside native drag.

##### Notes

A named folder via `--as-dir NAME` is the first grouped-output follow-up. Evaluate ZIP separately when there is a sharing workflow that needs an archive. The Yazi Put binding can build on stable UUID selection.


## Conversation Transcript

_No comments._
