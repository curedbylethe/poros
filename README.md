# Poros

[日本語](README_ja.md) · [MIT](LICENSE) · [Verification and security decisions](verification/README.md)

Poros stages local paths from a terminal in a floating macOS shelf. Only a user drag releases native file URLs. The mini panel offers **all** entries. Expand it to inspect paths and select rows. Poros never monitors or changes the general clipboard.

**Local prototype only.** Use disposable, ordinary local files in a trusted account. Same-account processes can list or change the shelf. Do not grant Full Disk Access. FDA-off recipient reads, directories and protected locations are unverified. A successful add confirms GUI admission only.

## Build and run

Use macOS 13+ with a Swift 5.9+ toolchain and macOS SDK. Quit Poros before rebuilding. Run from the repository root in a graphical session.

```sh
swift build
swift test
./build.sh
export PATH="$PWD/build:$PATH"
poros add -- README.md Resources/AppIcon.png
poros list --json
poros show
poros hide
poros clear
```

Keep `build/poros` beside `build/ClipScylf.app` in a trusted directory. The inherited bundle filename remains for compatibility. The executable is PorosGUI and the ID is local.poros. Signing uses CODESIGN_IDENTITY, the first available Apple Development identity or ad-hoc signing. No daemon or login item is installed. A CLI symlink follows its real location. After moving both files, update PATH or the symlink. To upgrade, quit the old GUI explicitly and replace both files. To uninstall, quit and remove the pair and your PATH entry.

## Commands

- `poros add [--] PATH...` stages a batch. Use `--` before dash names. The shell expands globs. Quote variables and pass selections as `poros add -- "$@"`. Relative paths start at the CLI working directory.
- `poros add --stdin0` reads nonempty UTF-8 paths, each ending in NUL, through EOF. Empty input, empty records and incomplete final records fail. Example: `find Resources -type f -print0 | poros add --stdin0`. The CLI cannot detect an upstream producer failure that leaves complete records.
- `poros show` opens the expanded panel. Only add and show launch the adjacent app. Add reveals the mini panel when hidden. Closing the full panel returns to mini when populated.
- `poros hide` hides both panels without clearing the shelf. `poros clear` forgets all references. Both succeed while stopped. Quitting discards the session.
- `poros list` prints a JSON array of absolute paths, or `[]` when stopped. `poros list --json` returns objects with `id` and `path` in the same order.
- `poros remove ID` forgets one entry using its session UUID. Malformed IDs are usage errors. Unknown IDs fail even when stopped.
- `poros status` prints `running N` or `stopped 0`. `poros status --json` prints e.g. `{"count":2,"state":"running"}`. Unavailable services produce errors.
- `poros help`, `--help` and `--version` run locally.

Mutations succeed silently. Errors go to stderr. Exit codes are 0 success, 2 usage or UTF-8, 3 missing path or ID, 4 access denied, 5 service startup, contention or unsafe endpoint, 6 incompatible version, 7 rejected type or limit, 8 lost or invalid reply. **After exit 8 inspect the shelf before retrying.** A mutation may have committed. For access errors check the resolved target and GUI permission separately. Remove or re-add stale entries.

The GUI validates the whole batch before committing and rejects volumes without the Darwin MNT_LOCAL flag. Path resolution can still touch a slow mount. Drag revalidation is synchronous. Symlinks use the resolved target. Hard-link names stay distinct. Directories count as one reference and can expose descendants. File contents are never pinned. The first occurrence of each resolved path wins. Re-adding moves it to the front and preserves its ID when device, inode and creation time match. A detected replacement receives a new ID. Up to 256 operands and 20 distinct entries per batch are accepted. Paths must fit Darwin PATH_MAX including the terminator. Stdin and each encoded JSON frame have separate 128 KiB limits. New entries evict the oldest above 20.

## Local IPC

Protocol v2 adds UUID correlation and entry IDs. Each connection carries one UTF-8 JSON request and reply with a four-byte big-endian length. Frame reads and writes have four-second deadlines. Eight workers handle clients. The GUI holds a lifetime lock under Darwin's user temp directory. A separate lock serializes cold starts. Launch Services substitution is disabled. Launch completion and readiness are bounded. The CLI checks the socket peer PID against the adjacent running bundle before sending paths. Only connection establishment is retried.

Both sides check peer UID. The unsandboxed GUI has its own authority. Paths convey no terminal permissions. Bundle matching cannot authenticate a signer. See the [threat model and test matrix](verification/README.md) before use. The [Yazi shell example](examples/yazi/README.md) is experimental. No editor or terminal integration is required.

Derived from ClipScylf by hann-solo under the [MIT license](LICENSE).
