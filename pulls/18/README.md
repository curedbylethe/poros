# Pull Request #18: Add Yazi integration install and doctor commands

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5900336685` | Issue ID: `7093950947`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-18T03:49:15Z` | Updated: `2026-12-18T14:06:42Z` | Closed: 2026-12-18T14:06:42Z | Merged at: 2026-12-18T14:06:42Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `ec4806bfa42766a4319a2296613f5af947eb9fad`
- Head: `curedbylethe:feat/yazi-integration-commands` @ `4f32b320679dd9a814bc37de32968fd148045dbb` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary

- Add `poros integration install yazi` to install the bundled adapter without overwriting an existing plugin or keymap. Print the Yank and Put bindings for manual merge.
- Add `poros integration doctor yazi` to check plugin integrity, inherited PATH, the tested Yazi version, and common keymap conflicts.
- Document both commands and cover them in the Yazi integration check.

##### Verification

- Swift build and 34 tests passed.
- Signed release build, installer checks, and CLI smoke tests passed.
- Signed rebuild and Yazi 26.9.1 PTY suite passed after review fixes.
- Independent review confirmed the HOME fallback and warnings for append-only bindings that Yazi defaults can shadow. No blocking findings remained.


## Conversation Transcript

### Comment `7842572984` — `curedbylethe` (id `106576103`) (`2026-12-18T14:00:15Z`)

Canonical JSON: [`comments/7842572984.json`](comments/7842572984.json)

##### Plan review

Reviewed head [`4f32b320679dd9a814bc37de32968fd148045dbb`](https://github.com/curedbylethe/poros/commit/4f32b320679dd9a814bc37de32968fd148045dbb).
Base `main`, merge base [`ed4f4fde9f7ff51e3b2441d5e5328b651e96704d`](https://github.com/curedbylethe/poros/commit/ed4f4fde9f7ff51e3b2441d5e5328b651e96704d).
Findings refer to the reviewed head. Fixes land in commits on top of it.

The CLI installs the bundled Yazi adapter and prints key bindings for manual merge. Doctor checks plugin bytes, inherited PATH, the tested Yazi version, and common keymap conflicts.

**Verdict.** Ship with v1.0.2. Zero blocking findings. [macOS CI](https://github.com/curedbylethe/poros/actions/runs/50220024563) passed for the reviewed head.

##### Claims

| Origin | Claim | Verdict | Evidence |
| --- | --- | --- | --- |
| PR summary | Add `poros integration install yazi` to install the bundled adapter without overwriting an existing plugin or keymap. Print the Yank and Put bindings for manual merge. | Met | A focused check of the reviewed source preserved the keymap bytes, reported an identical reinstall, and returned exit `7` while preserving custom plugin bytes. [Sources/poros/Yazi.swift](https://github.com/curedbylethe/poros/blob/4f32b320679dd9a814bc37de32968fd148045dbb/Sources/poros/Yazi.swift#L27) |
| PR summary | Add `poros integration doctor yazi` to check plugin integrity, inherited PATH, the tested Yazi version, and common keymap conflicts. | Met by source inspection | The checks cover the advertised inputs and common layouts. [Sources/poros/Yazi.swift](https://github.com/curedbylethe/poros/blob/4f32b320679dd9a814bc37de32968fd148045dbb/Sources/poros/Yazi.swift#L97) |
| PR summary | Document both commands and cover them in the Yazi integration check. | Met by source inspection | The guide explains setup and diagnostics. The harness asserts install preservation, version and PATH diagnostics, and keymap conflicts. [examples/yazi/README.md](https://github.com/curedbylethe/poros/blob/4f32b320679dd9a814bc37de32968fd148045dbb/examples/yazi/README.md#L3) · [verification/yazi.py](https://github.com/curedbylethe/poros/blob/4f32b320679dd9a814bc37de32968fd148045dbb/verification/yazi.py#L45) |
| Release decision | Merge with the v1.0.2 tag. | Pending release | The installed Homebrew 1.0.1 CLI returned exit `2` for `integration doctor yazi`. The release plan resolves the mismatch once the Homebrew formula serves v1.0.2 with this change. |

**Investigated.** Existing custom adapter and pre-existing keymap. The focused install check returned exit `7` for the custom plugin and preserved both files.

**Not checked.** The local packaged build did not complete. The full Yazi PTY suite, live GUI checks, and published v1.0.2 formula were not independently verified.

&lt;!-- plan-review head=4f32b320679dd9a814bc37de32968fd148045dbb --&gt;


## Inline Review Threads

_No inline review comments._
