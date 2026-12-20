# Pull Request #5: Complete the Poros CLI and keep drag panels visible across Spaces

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5805429118` | Issue ID: `6981355969`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-13T13:53:06Z` | Updated: `2026-12-13T13:55:43Z` | Closed: 2026-12-13T13:55:42Z | Merged at: 2026-12-13T13:55:42Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `d615156eeda0bb7d19c77fa2d141a543c67da21d`
- Head: `curedbylethe:foundation-hardening` @ `d692d2bdae29180885ddb582ba04b34a46866955` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary

- Add NUL-delimited input, show, hide, remove, status, JSON queries and stable session IDs. Preserve atomic batches and avoid replay after lost replies.
- Harden startup, app selection, local socket handling and file identity checks. Reject nonlocal volumes and explain unavailable drag selections.
- Keep both panels visible when switching Spaces and full-screen apps. Preserve row selection during reordering.
- Add macOS CI, regression tests, a CLI smoke test and a local browser receiver for checking file hashes.

##### Verification

- Swift build, 15 tests, ad-hoc app build and strict signature verification passed locally on macOS 27.0.1 arm64.
- Live smoke test passed, including concurrent cold starts and atomic rejection of a denied file.
- The reporter confirmed that Poros now follows the switch from cmux to Safari.

##### Remaining checks

Terminal Full Disk Access was enabled. GUI consent was unknown. Receiver hashes with FDA disabled, protected locations and the full Stage Manager and display matrix remain unverified. Same-account processes can still manipulate the shelf. This is a local prototype.

Related to #1, #2 and #3. All three retain outstanding acceptance criteria.

## Conversation Transcript

_No comments or submitted reviews._

## Inline Review Threads

_No inline review comments._
