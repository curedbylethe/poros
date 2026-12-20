# Pull Request #4: Drive the macOS file shelf from the Poros CLI

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5804960164` | Issue ID: `6980783982`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-13T13:04:53Z` | Updated: `2026-12-13T13:05:54Z` | Closed: 2026-12-13T13:05:54Z | Merged at: 2026-12-13T13:05:54Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022`
- Head: `curedbylethe:feat/cli-shelf` @ `9a791f7c9b9899fd62982982f377d21cdfe250e6` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary
- Replace clipboard polling with `poros add`, `list` and `clear`. Start the adjacent GUI on demand.
- Validate batches before updating the in-memory shelf. Keep the existing AppKit drag sources.
- Use a private Unix socket with peer UID checks, bounded messages and acknowledgments after commit.
- Document installation, Yazi usage and manual verification.

##### Verification
- `swift test` passed all six tests.
- `./build.sh` and strict code signature verification passed with ad-hoc signing.
- Live macOS checks covered concurrent cold starts with one GUI process, Unicode paths, directories, duplicate ordering and clearing without changing source contents.

##### Remaining checks
Verify native drops into Mail, Teams and browsers with Full Disk Access disabled. Protected locations remain unverified. The GUI retains its unsandboxed configuration. Other processes under the same account can access or impersonate the service.

Related to #1, #2 and #3.

## Conversation Transcript

_No comments or submitted reviews._

## Inline Review Threads

_No inline review comments._
