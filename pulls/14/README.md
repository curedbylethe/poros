# Pull Request #14: Add copy-only Put for staged files

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5851145778` | Issue ID: `7035686774`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T19:49:58Z` | Updated: `2026-12-16T01:44:15Z` | Closed: 2026-12-16T01:44:15Z | Merged at: 2026-12-16T01:44:15Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `b5e952de16143dde14b78ccee8fac17775fc8cc3`
- Head: `curedbylethe:feat/poros-put` @ `8098461a87eaccb6c484e1ec978119a8239ddfed` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Goal

As a terminal user, I want to copy selected Poros snapshots into the working directory so I can reuse the shelf without leaving the terminal.

##### What changed

- Add `poros put` with explicit positions, ranges, UUIDs, or `--all`, and `poros list --numbered`. Preserve the existing list output and keep selected entries on the shelf.
- Resolve and open selected snapshots together. Protocol v4 passes read-only descriptors to the paired CLI, which copies to the working directory or `--to DIR`. Both bundled executables must be updated together.
- Check every destination before copying and publish with exclusive rename. Preserve quarantine, clear inherited ACLs before creating output files, and report completed filenames if a publication conflict interrupts the batch.

##### Challenges

Publication uses an exclusive rename after a full preflight. A competing writer can still create a destination during copying, so Put reports the files that it finished publishing before the conflict.

##### Plan deviations

None.

##### Follow-ups

None required to complete the CLI export.

##### Acceptance criteria

- [x] Select by position, comma-separated combination, inclusive range, UUID, or all. Swift and packaged CLI tests exercise valid and invalid selections.
- [x] Add numbered human-readable output. The packaged smoke confirms both existing JSON list contracts and numbered order.
- [x] Copy to the working directory or `--to DIR` and keep entries on the shelf. Smoke verifies both destinations and compares the shelf before and after Put.
- [x] Reject existing destinations and duplicate names. A manual race check verifies that a competing file stays intact and completed files appear in the error.
- [x] Verify one, several, and 20 files, unusual names, failed destinations, and access after shelf cleanup. Swift and packaged tests cover those cases, including inherited ACLs and quarantine. Independent review passed.

`swift build` and `swift test` passed (32 tests).
The signed app build, installer checks, and packaged smoke passed with `./build.sh`, `zsh verification/install.zsh`, and `python3 verification/smoke.py`. `python3 verification/yazi.py` passed on rerun after one simulated keypress produced no recorded command.

Closes #12


## Conversation Transcript

_No comments or submitted reviews._

## Inline Review Threads

_No inline review comments._
