# Pull Request #10: fix: cap portal list height at five rows

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5845855825` | Issue ID: `7029474345`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T14:52:59Z` | Updated: `2026-12-15T15:16:32Z` | Closed: 2026-12-15T15:16:32Z | Merged at: 2026-12-15T15:16:32Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `0acfb52e8a65f08267fed8fffa16ad59c6764021`
- Head: `curedbylethe:fix/cap-portal-list-height` @ `9c22a62034409e001ce4062e0abe4f07a8bd2450` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Goal

Keep the portal list compact as items are added.

##### What changed

The manifest grows through five rows, then uses its existing scroll view to show additional items.

##### Verification

- `swift build --disable-sandbox` passed.
- `swift test --disable-sandbox --skip-build` passed all 30 tests after rebuilding the test bundles.
- `./build.sh`, `zsh verification/install.zsh`, and `python3 verification/smoke.py` passed.

##### Acceptance criteria

- [x] Rows one through five each increase the viewport height.
- [x] Row six leaves the viewport height unchanged and remains reachable by scrolling.

##### Follow-ups

Independent review is pending.


## Conversation Transcript

_No comments or submitted reviews._

## Inline Review Threads

_No inline review comments._
