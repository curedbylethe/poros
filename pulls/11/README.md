# Pull Request #11: ci: fix macOS runner queue cancellations and clone compatibility

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5846992814` | Issue ID: `7030807828`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T15:52:08Z` | Updated: `2026-12-15T15:53:31Z` | Closed: 2026-12-15T15:53:31Z | Merged at: 2026-12-15T15:53:31Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `e9c1d4f0119f094f004fff45cb1d4ff9102d3c31`
- Head: `curedbylethe:fix/ci-macos-compat` @ `02052517b030f1d94e19c1ad2e2b4c0d5507dd5a` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary

- Run the macOS workflow on `macos-15-intel`; `macos-latest` (arm64) jobs queued without acquiring a runner and were cancelled at 15 minutes.
- Drop `CLONE_NOFOLLOW_ANY` and `CLONE_RESOLVE_BENEATH` from `fclonefileat` flags. macOS 15 returns `EINVAL` for `CLONE_RESOLVE_BENEATH`; the destination is one validated filename, so the newer path flags are unnecessary.

##### Verification

- CI run [49577965465](https://github.com/curedbylethe/poros/actions/runs/49577965465) passed on commit `3970e36`: `swift build`, `swift test`, `./build.sh`, `codesign --verify --strict` (1m55s).
- Local: `swift build`, `swift test`, `CODESIGN_IDENTITY=- ./build.sh`, `codesign --verify --strict build/Poros.app` passed.

## Conversation Transcript

_No comments or submitted reviews._

## Inline Review Threads

_No inline review comments._
