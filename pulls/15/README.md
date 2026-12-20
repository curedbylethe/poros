# Pull Request #15: Package Yazi integration with Poros Yank and Put

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5851989525` | Issue ID: `7036682761`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T20:41:31Z` | Updated: `2026-12-16T01:44:16Z` | Closed: 2026-12-16T01:44:16Z | Merged at: 2026-12-16T01:44:16Z
- Merge commit SHA: _null_
- Base: `curedbylethe:feat/poros-put` @ `8098461a87eaccb6c484e1ec978119a8239ddfed`
- Head: `curedbylethe:feat/yazi-poros` @ `812e62b858adf217c6675b9481be85ddd22933fb` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Goal

As a Yazi user, I want one documented plugin install step and familiar Poros shortcuts so I can stage and put files from the active tab.

##### What changed

- Include the native Yazi adapter in the signed Poros app. Document copying it from the installed bundle and merging the keymap.
- Use `;y` for Poros Yank and `;p` for Poros Put. Keep ordinary Yazi yank and paste available.
- Put one shelf item directly. For several items, use Yazi’s chooser to select a subset or all displayed entries. Send their UUIDs and the active directory as separate arguments.

##### Challenges

The shelf can change while the chooser is open. Put uses the UUIDs shown when the chooser opened, so a newly staged file cannot take the place of a selected file.

##### Plan deviations

None. The base is PR #14’s `feat/poros-put` branch.

##### Follow-ups

GitHub issue closure applies when the PR targets the default branch.

##### Acceptance criteria

- [x] The signed bundle includes the plugin. The installer check compares the installed plugin with the source, the documented shell setup was checked, and the Yazi PTY loads it from the signed bundle.
- [x] The documented keymap covers migration and conflicts. Installation leaves Yazi configuration edits to the user.
- [x] The recorder verifies the active directory, immediate Put, subset and all selection, cancellation, and displayed UUIDs after a shelf change. A live Yazi run verifies copied bytes and shelf retention.
- [x] The recorder verifies separate arguments, hover and selection, unusual filenames, an empty shelf, and visible errors. Live checks cover denied files and the shelf limit.

`swift build`, `swift test` (32 tests), the signed app build, `zsh verification/install.zsh`, `python3 verification/smoke.py`, and the Yazi recorder, live, denied, and limit checks passed. Independent review passed with zero blocking findings.

Closes #13


## Conversation Transcript

_No comments or submitted reviews._

## Inline Review Threads

_No inline review comments._
