# Poros

[日本語](README_ja.md) · [MIT](LICENSE) · [Verification and security decisions](verification/README.md)

Poros stages local files from a terminal into a floating macOS shelf as copy-only point-in-time snapshots (`NSDragOperation.copy`). Drag files out of the shelf or run `poros put` to copy them into a directory. The mini panel offers **all** entries. Expand it to inspect items and select rows. Poros never monitors or changes the general clipboard.

Use ordinary local files in a trusted account. Other processes running as your user can list, copy, or change the shelf. Leave Full Disk Access off. See the [verification record](verification/README.md) for native drag coverage.

## Copy-only snapshot behavior

Unlike earlier reference-only prototypes, `poros add` now stages CLI-owned snapshots under `DARWIN_USER_TEMP_DIR` (`poros/spool/`) using APFS `fclonefileat` cloning, or bounded descriptor-based copying (up to `128 MiB`) on cross-volume or non-APFS local mounts:

- **Copy-only contract:** Dropping a staged item opens or copies the session snapshot, not the original file. Edits made by a recipient never modify the original source.
- **Point-in-time independence:** Editing, renaming, or deleting the original file after `poros add` does not alter staged entries. Re-adding the same path creates a fresh snapshot with a new UUID.
- **Regular local files only:** Symlinks resolve to regular-file targets at open time (`MNT_LOCAL` required). Directories, special files, and remote volumes are rejected (`exit 7`); directory staging is deferred.
- **Retention and quotas:** Removed, cleared, or evicted (>20) items leave the shelf immediately and remain readable on disk for a `30 s` grace period (`activeDrags == 0`), pinned across active drags. Total logical staged bytes (`active + retired`) are capped at `1 GiB`. Quitting Poros discards the session and deletes staged objects immediately.
- **Metadata policy:** `com.apple.quarantine` is preserved; `com.apple.ResourceFork`, custom xattrs, ACLs, and immutable/append BSD flags are stripped; staged snapshots have mode `0o400` and `nlink == 1`.

## Install with Homebrew

```sh
brew tap curedbylethe/tap
brew install curedbylethe/tap/poros
```

Homebrew 7 may ask you to run `brew trust --formula curedbylethe/tap/poros` first. The formula uses your Mac’s Swift toolchain to compile Poros and sign the app ad hoc. It requires Swift 5.9 or later. Poros quits when Homebrew removes its running executable. Quitting discards the session shelf. If Homebrew keeps the previous version on disk after an upgrade, use `poros quit` from that installation or Quit from its menu.

## Build and install

Use a graphical macOS session, macOS 13+ SDK and Swift 5.9+. The build targets the host architecture. Local evidence covers arm64 on macOS 27.0.1 only. Quit any old Poros first. **Quitting discards the session shelf and staged snapshots.** From the repository root:

```sh
swift build
swift test
./build.sh
./install.sh
export PATH="$HOME/.local/bin:$PATH"
command -v poros
poros status
d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
touch "$d/one file"
poros add -- "$d/one file"
poros list --json
```

The installer copies the signed build to `~/Applications/Poros.app` and links `~/.local/bin/poros` to `Contents/MacOS/poros-cli`. The GUI is `Contents/MacOS/Poros` with ID `local.poros`. Signing uses `CODESIGN_IDENTITY`, the first Apple Development identity or ad-hoc signing. Set `CODESIGN_IDENTITY=-` for ad-hoc builds. For checkout-only use, put `$PWD/build` on PATH instead. A standalone CLI copy cannot access the service.

Use trusted directories you own. No sudo, configuration edits, login item or automatic updates. To customize, export absolute `POROS_APP_DIR` and `POROS_BIN_DIR` before installation and use the same settings for upgrades and removal. Add the chosen bin directory to PATH in each terminal as needed.

- **Upgrade** after quitting with `./build.sh && ./install.sh upgrade`. Never replace a running bundle. For exit 5 check the link and running installation. For exit 6 quit the incompatible GUI and rebuild both executables. No automatic restart. Remove old PATH entries pointing at the inherited paired layout. No privacy grants migrate.
- **Move** the whole app while stopped. Inspect `readlink "$HOME/.local/bin/poros"`. Only if it points to your previous CLI, unlink that symlink and run `ln -s "/absolute/new/Poros.app/Contents/MacOS/poros-cli" "$HOME/.local/bin/poros"`. Update `POROS_APP_DIR`.
- **Remove** after quitting with `./install.sh uninstall`. This checks the signed bundle and exact symlink before deleting the installed pair. If checks fail, inspect both paths manually. Remove any optional shell or Yazi configuration you added yourself.

## Commands

- `poros add [--] PATH...` stages a batch of regular local files. Use `--` before dash names. The shell expands globs. Quote variables and pass selections as `poros add -- "$@"`. Relative paths start at the CLI working directory.
- `poros add --stdin0` reads nonempty UTF-8 paths, each ending in NUL, through EOF. Empty input, empty records and incomplete final records fail. Example: `find Resources -type f -print0 | poros add --stdin0`. The CLI cannot detect an upstream producer failure that leaves complete records.
- `poros show` opens the expanded panel. Only add and show launch the paired app. Add reveals the mini panel when hidden. Closing the full panel returns to mini when populated.
- `poros hide` hides both panels without clearing the shelf. `poros clear` retires all staged entries. Both succeed while stopped. Quitting discards the session and deletes staged objects.
- `poros quit` asks the paired app to quit and waits for it to exit. It succeeds if Poros is already stopped. Quitting deletes staged copies and leaves the original files intact.
- `poros list` prints a JSON array of staged filenames, or `[]` when stopped. `poros list --json` returns objects with `id`, `name`, `size` and `method` (`"clone"` or `"copy"`) in shelf order, without exposing temporary spool paths or original paths.
- `poros list --numbered` prints 1-based shelf positions and quoted filenames. Positions can change when the shelf changes.
- `poros put SELECTION [--to DIR] [--as-dir NAME]` copies selected snapshots into the working directory or an existing local directory. Use numbers, inclusive ranges such as `1,3,6...9`, UUIDs from `list --json`, or `--all` as the entire selection. Use UUIDs when the shelf may change between listing and copying.
- `poros remove ID` retires one entry using its session UUID. Malformed IDs are usage errors. Unknown IDs fail even when stopped.
- `poros status` prints `running N` or `stopped 0`. `poros status --json` prints e.g. `{"count":2,"state":"running"}`. Unavailable services produce errors.
- `poros integration install yazi` installs the bundled plugin and prints the bindings to merge. Existing plugins and keymaps are preserved.
- `poros integration doctor yazi` checks the plugin, inherited PATH, tested Yazi version, and Yank/Put keymap conflicts. Run it from the shell that launches Yazi.
- `poros help`, `--help` and `--version` run locally (`poros 1.0.1`).

Put keeps the shelf intact and prints a JSON array of copied basenames in shelf order. A selection resolves against one shelf snapshot. Put fails before copying if any selection is invalid, a destination file exists, or selected basenames conflict under the destination filesystem's naming rules. If another process creates a destination while Put runs, Put refuses to replace it. If publication fails after some files are published, stderr lists the completed files. Copies preserve quarantine and are created with private permissions.

Use `poros put 1,3 --as-dir "My Export"` to copy into a new subdirectory of the working directory. Add `--to DIR` to choose another parent. `NAME` must be a single directory name. Put publishes the directory after all copies succeed and fails if the name already exists.

Shelf mutations succeed silently. Errors go to stderr. Exit codes are 0 success, 2 usage or UTF-8, 3 missing path or ID, 4 access denied (or 10 s open timeout), 5 service startup, contention or unsafe endpoint, 6 incompatible version, 7 rejected type, volume, quota or invalid object, 8 lost or invalid reply. **After exit 8 inspect `poros list` before retrying.** A mutation may have committed.

## Local IPC

Protocol v4 retains staging requests of the form `{batchId, objects: [{objectId, filename, size, method}]}` so the GUI never opens caller-supplied original paths. Each connection carries one UTF-8 JSON request and reply with a four-byte big-endian length. A successful Put reply also carries verified read-only file descriptors over the Unix socket. The CLI opens the destination and writes the copies. The GUI receives no destination paths, and open descriptors keep selected snapshots readable after removal or shutdown cleanup. Frame reads and writes have four-second deadlines. Eight workers handle clients. The GUI holds a lifetime lock under Darwin's user temp directory, runs startup orphan recovery under that lock, and validates staged objects off the main queue before atomic `renameat` admission. A separate lock serializes cold starts. Launch Services substitution is disabled. Launch completion and readiness are bounded. Incompatible protocol versions fail with exit `6` without restarting the running service. Only connection establishment is retried.

Both sides check peer UID (`0700` spool/root and `0600` socket permissions isolate other accounts only). Private filesystem permissions do **not** authenticate processes under the same UID; bundle matching cannot authenticate an ad-hoc signer. See the [threat model and test matrix](verification/README.md) and [decision record](verification/decision-record.md) before use. See the [Yazi plugin and configurable bindings](examples/yazi/README.md). No editor or terminal integration is required.

Derived from ClipScylf by hann-solo under the [MIT license](LICENSE).

## Terminal workflows

Use any local terminal. In Bash or Zsh, quote each argument. The shell expands the glob before Poros starts. Check matches first. These examples assume disposable fixtures.

```sh
files=("$d"/*)
poros add -- "${files[@]}"
poros add -- "$d/one file"
find "$d" -type f -print0 | poros add --stdin0
fd --type f --print0 . "$d" | fzf --multi --read0 --print0 | poros add --stdin0
poros status --json
poros list
poros list --json
poros list --numbered
mkdir "$d/export"
poros put 1 --to "$d/export"
poros remove "$id"  # set id to the exact session UUID from list --json
```

Use NUL-capable versions of fd and fzf. Cancellation with no output causes empty-input exit 2. If producer success matters, save output in a private temporary file and check the producer before feeding the file to Poros. Pipeline status alone cannot undo a mutation. Never retry exit 8 automatically.

### Completions

Choose one optional setup from the checkout. These static scripts never query the shelf. For Bash, run `source examples/completions/poros.bash`. For Zsh add `fpath=("$PWD/examples/completions" $fpath)` before `autoload -Uz compinit && compinit`. For Fish, run `source examples/completions/poros.fish`. Use absolute paths in persistent configuration.

### Helix

Use constant commands in a local session that inherits PATH:

```text
:sh poros show
:sh poros hide
:sh poros status
```

[Helix 25.07.1 command expansion](https://github.com/helix-editor/helix/blob/25.07.1/book/src/command-line.md) substitutes buffer names into shell text before parsing. Quotes inside names can break quoting. No safe arbitrary-filename bridge was verified. For a saved local buffer, use a companion shell with tab completion and `poros add -- "$file"` or select it in Yazi. Skip unsaved and remote buffers.
