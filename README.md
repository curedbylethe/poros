# Poros

[日本語](README_ja.md) · [MIT](LICENSE) · [Verification and security decisions](verification/README.md)

Poros stages local paths from a terminal in a floating macOS shelf. Only a user drag releases native file URLs. The mini panel offers **all** entries. Expand it to inspect paths and select rows. Poros never monitors or changes the general clipboard.

**Local prototype only.** Use disposable, ordinary local files in a trusted account. Same-account processes can list or change the shelf. Do not grant Full Disk Access. FDA-off recipient reads, directories and protected locations are unverified. A successful add confirms GUI admission only.

## Build and install

Use a graphical macOS session, macOS 13+ SDK and Swift 5.9+. The build targets the host architecture. Local evidence covers arm64 on macOS 27.0.1 only. Quit any old Poros first. **Quitting discards the in-memory shelf.** If upgrading from the adjacent layout, move the old standalone `build/poros` aside first. From the repository root:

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

- `poros add [--] PATH...` stages a batch. Use `--` before dash names. The shell expands globs. Quote variables and pass selections as `poros add -- "$@"`. Relative paths start at the CLI working directory.
- `poros add --stdin0` reads nonempty UTF-8 paths, each ending in NUL, through EOF. Empty input, empty records and incomplete final records fail. Example: `find Resources -type f -print0 | poros add --stdin0`. The CLI cannot detect an upstream producer failure that leaves complete records.
- `poros show` opens the expanded panel. Only add and show launch the paired app. Add reveals the mini panel when hidden. Closing the full panel returns to mini when populated.
- `poros hide` hides both panels without clearing the shelf. `poros clear` forgets all references. Both succeed while stopped. Quitting discards the session.
- `poros list` prints a JSON array of absolute paths, or `[]` when stopped. `poros list --json` returns objects with `id` and `path` in the same order.
- `poros remove ID` forgets one entry using its session UUID. Malformed IDs are usage errors. Unknown IDs fail even when stopped.
- `poros status` prints `running N` or `stopped 0`. `poros status --json` prints e.g. `{"count":2,"state":"running"}`. Unavailable services produce errors.
- `poros help`, `--help` and `--version` run locally.

Mutations succeed silently. Errors go to stderr. Exit codes are 0 success, 2 usage or UTF-8, 3 missing path or ID, 4 access denied, 5 service startup, contention or unsafe endpoint, 6 incompatible version, 7 rejected type or limit, 8 lost or invalid reply. **After exit 8 inspect the shelf before retrying.** A mutation may have committed. For access errors check the resolved target and GUI permission separately. Remove or re-add stale entries.

The GUI validates the whole batch before committing and rejects volumes without the Darwin MNT_LOCAL flag. Path resolution can still touch a slow mount. Drag revalidation is synchronous. Symlinks use the resolved target. Hard-link names stay distinct. Directories count as one reference and can expose descendants. File contents are never pinned. The first occurrence of each resolved path wins. Re-adding moves it to the front and preserves its ID when device, inode and creation time match. A detected replacement receives a new ID. Up to 256 operands and 20 distinct entries per batch are accepted. Paths must fit Darwin PATH_MAX including the terminator. Stdin and each encoded JSON frame have separate 128 KiB limits. New entries evict the oldest above 20.

## Local IPC

Protocol v2 adds UUID correlation and entry IDs. Each connection carries one UTF-8 JSON request and reply with a four-byte big-endian length. Frame reads and writes have four-second deadlines. Eight workers handle clients. The GUI holds a lifetime lock under Darwin's user temp directory. A separate lock serializes cold starts. Launch Services substitution is disabled. Launch completion and readiness are bounded. The CLI checks the socket peer PID against the paired running bundle before sending paths. Only connection establishment is retried.

Both sides check peer UID. The unsandboxed GUI has its own authority. Paths convey no terminal permissions. Bundle matching cannot authenticate a signer. See the [threat model and test matrix](verification/README.md) before use. See the [Yazi plugin and configurable bindings](examples/yazi/README.md). No editor or terminal integration is required.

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
