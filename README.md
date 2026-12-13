# Poros

[日本語](README_ja.md) · [MIT](LICENSE)

Stage files from a terminal and drag them from a floating macOS tray into Mail, Teams or a browser. Poros replaces ClipScylf's clipboard watcher. It never reads or writes the general clipboard.

## Build and run

Use macOS 13+ with a Swift 5.9+ toolchain and macOS SDK. Run these commands from the repository root in a local graphical session.

```sh
swift test
./build.sh
export PATH="$PWD/build:$PATH"
poros add README.md Resources/AppIcon.png
poros add ./examples/
poros list
poros clear
```

Keep `build/poros` beside `build/ClipScylf.app` when installing or moving them. The bundle directory retains its old build name. Its executable is PorosGUI and its ID is local.poros. Add the containing directory to PATH in your shell profile. Quit any running copy before rebuilding. The build uses CODESIGN_IDENTITY, the first available Apple Development identity, or ad-hoc signing. No helper daemon or login item is installed.

## Commands

- `poros add [--] PATH...` launches the adjacent app if needed. Quote spaces and wildcards. Use `--` before names starting with a dash. Relative paths start in the CLI working directory. Paths must be UTF-8. Directories stay single items. Symlinks use the resolved target name. Missing targets, unreadable items and special files fail the whole batch.
- `poros list` prints a JSON array of absolute paths, newest batch first. A stopped app has an empty shelf.
- `poros clear` forgets references only. It also succeeds while stopped. Neither list nor clear starts the GUI.
- `poros --help` and `poros --version` run locally.

Mutations succeed silently. Errors go to stderr. Exit codes are 0 success, 2 usage or encoding, 3 missing path, 4 access failure, 5 service unavailable or unsafe, 6 incompatible version, 7 rejected request or limit, 8 lost or invalid reply. After exit 8 inspect the shelf before retrying. The operation may have committed.

The first occurrence of each resolved path wins within a batch. Re-adding moves it to the front. Up to 256 operands and 20 distinct paths per submission are accepted. New batches evict the oldest entries above 20. Quitting discards all state. Closing a panel keeps the menu bar app running.

### Yazi

With poros on Yazi's PATH, add this to keymap.toml for selected or hovered paths. The old clipboard examples are obsolete.

```toml
[[mgr.prepend_keymap]]
on = [";", "p"]
run = '''shell --confirm 'poros add -- "$@"' '''
desc = "Add to Poros"
```

## Architecture and trust

The CLI sends one length-prefixed JSON request per Unix stream connection. This supports replies without a network port, helper or external dependency. The four-byte big-endian length bounds each payload to 128 KiB. A request looks like `{"v":1,"op":"add","paths":["/tmp/example"]}`. List and clear use empty arrays. The server validates version, operation, operands and filesystem metadata. Eight connections can run concurrently. Reads and writes each have a four-second deadline.

The CLI connects first. For an absent service, add requests a nonactivating Launch Services start and waits up to six seconds for readiness. Only connection establishment is retried. The GUI holds an exclusive kernel lock in a private directory under Darwin's user temp directory. A replacement owner checks and removes stale sockets after a crash or exit. Both peers check effective UID using getpeereid. Another process running as you can impersonate Poros, submit files, list paths or clear the shelf. Keep the installation directory trusted.

PorosCore prepares a validated change off the UI thread. The GUI serializes commits on the main queue and replies after commit. Concurrent requests follow commit order. SwiftUI observes Shelf. The mini panel and table recheck file identity and pass native NSURL references to AppKit's drag pasteboard. A beep indicates an unavailable item. Re-add changed files. Paths can still change after validation. File contents are never pinned.

This local build retains the unsandboxed AppKit configuration. No new entitlements, Accessibility permission, clipboard permission or Full Disk Access grant is requested. The GUI needs its own read access. A path conveys no terminal permission. macOS can prompt or block protected locations and receivers can reject drops. Test ordinary local files first. Avoid granting broad access to an IPC-facing app. Paths live in memory and may appear in shell history or process arguments. Sandboxed handoff, authenticated service identity, protected folders, network volumes and simultaneous login sessions remain unverified.

## Manual verification

1. Quit Poros. Leave Full Disk Access off. Copy a recognizable text marker in another app.
2. Run `poros add README.md Resources/AppIcon.png`. Check the mini tray shows two items. Drag into a Mail draft and verify both filenames.
3. Expand the tray, select one row and drag to a browser upload control. Verify the name without submitting. Run another add and check the same panel updates.
4. Run `poros clear`. Check both source files still exist. Add again with the empty full panel open. Close it and check the mini tray returns.
5. Paste into a text editor and verify the original marker. Quit and confirm `poros list` prints `[]`. Repeat on each supported macOS version and record denied locations separately.
