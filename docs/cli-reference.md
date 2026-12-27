# Poros CLI and shelf reference

This reference covers every `poros` command, selector syntax, snapshot staging policy, floating panel control, and exit code.

## Command summary

| Command | Starts GUI | Behavior when stopped | Output on success |
| --- | --- | --- | --- |
| `poros add [--] PATH...` | Yes | Launches paired app and stages batch | Silent |
| `poros add --stdin0` | Yes | Launches paired app and stages batch | Silent |
| `COMMAND \| poros add --stdin --name NAME` | Yes | Launches paired app and stages the output | Silent |
| `poros show` | Yes | Launches paired app and opens **Transfer manifest** | Silent |
| `poros hide` | No | Succeeds | Silent |
| `poros clear` | No | Succeeds | Silent |
| `poros remove ID` | No | Fails with exit `3` | Silent |
| `poros quit` | No | Succeeds | Silent |
| `poros list` | No | Prints `[]` | JSON array of filenames |
| `poros list --json` | No | Prints `[]` | JSON array of item objects |
| `poros list --numbered` | No | Prints nothing | Numbered 1-based lines |
| `poros put SELECTION [--to DIR] [--as-dir NAME]` | No | Fails with exit `3` | JSON array of copied basenames |
| `poros put --all [--to DIR] [--as-dir NAME]` | No | Fails with exit `3` | JSON array of copied basenames |
| `poros status` | No | Prints `stopped 0` | `running N` or `stopped 0` |
| `poros status --json` | No | Prints `{"count":0,"state":"stopped"}` | JSON object |
| `poros integration install yazi` | No | Installs bundled plugin locally | Status and TOML snippet |
| `poros integration doctor yazi` | No | Checks Yazi setup locally | `OK` / `CHECK` report lines |
| `poros help` / `--help` | No | Runs locally | Usage text |
| `poros --version` | No | Runs locally | `poros 1.0.2` |

## Stage files with `poros add`

Stage one or more regular local files from the current working directory or by absolute path:

```sh
poros add -- path/to/file1 "path/to/file two"
```

- **Regular local files only:** Symlinks resolve to regular-file targets when opened (local mounts only, `MNT_LOCAL`). Directories, special files (such as FIFOs or sockets), and remote or virtual volumes reject the whole batch with exit `7`.
- **Leading dashes:** Place `--` before paths when any filename begins with `-`. Without `--`, any operand starting with `-` fails with exit `2`.
- **Relative paths:** Resolve from the CLI working directory before staging.
- **Deduplication and ordering:** Duplicate references to the same device and inode within one batch deduplicate before the batch count check. New batches prepend to the front of the shelf in operand order.
- **Fresh snapshots:** Re-adding a path creates a fresh snapshot with a new session UUID. Editing, renaming, or deleting the original file after `poros add` does not alter staged snapshots.

### Read NUL-delimited paths (`--stdin0`)

Use `--stdin0` when piping paths from tools that support NUL-separated output:

```sh
find Resources -type f -print0 | poros add --stdin0
```

- Every record must be nonempty valid UTF-8 terminated by a trailing NUL (`\0`) byte.
- Empty stdin, empty records (`\0\0`), invalid UTF-8, or a missing trailing NUL byte fail with exit `2`.
- Total stdin input is capped at `128 KiB` (`131072` bytes).
- Poros cannot detect an upstream producer error if the producer still emitted complete NUL records before exiting nonzero.

### Stage command output (`--stdin --name NAME`)

Pipe the output of a command into `poros add` to stage it as one file without creating a temporary file yourself:

```sh
git diff | poros add --stdin --name changes.patch
go test ./... 2>&1 | poros add --stdin --name tests.log
curl -fsSL "$url" | poros add --stdin --name response.json
```

- `--name` is required. `NAME` must be a single filename of at most `255` bytes, without `/`. It can start with `-`. A missing or invalid name fails with exit `2` before Poros reads any input.
- Poros copies the bytes unchanged, so text and binary output both work. It stages the entry when the input ends.
- Input is capped at `128 MiB`. Poros counts bytes as it reads and stops at the cap. Larger input fails with exit `7`, and Poros deletes the partial data.
- Empty input fails with exit `7`.
- Poros writes the data only to its private spool directory, never to the working directory.
- Poros reads the input once. If staging fails after that, run the command again. To keep output that you cannot produce again, save it to a file first, then stage that file.

#### When the upstream command fails

A pipe carries bytes, not an exit status. **Poros stages whatever the command wrote before it stopped, even if the command failed.** This keeps the log of a failing test run, but it can also stage a truncated download.

- If the command fails without writing anything, as `curl -f` does on an HTTP error, the empty input fails with exit `7`.
- By default, the shell reports only the exit status of `poros`. Run `set -o pipefail` in Bash or Zsh to make the pipeline report the upstream failure too. `pipefail` does not stop Poros from staging partial output.
- With `pipefail`, a nonzero status does not prove that nothing was staged. Check `poros list --json`, then delete an unwanted entry with `poros remove ID`.
- If Poros stops at the cap, the upstream command can fail with `SIGPIPE`, which shells report as status `141`.

To stage output only when the command succeeds, save it to a file first:

```sh
d=$(mktemp -d) &&
  curl -fsSL "$url" -o "$d/response.json" &&
  poros add -- "$d/response.json"
```

You can delete the directory afterward. The staged snapshot is independent of it.

### Staging limits

| Limit | Value | Scope |
| --- | --- | --- |
| Operands | `256` | Maximum paths per `add` call |
| Batch entries | `20` | Maximum unique files per `add` call |
| Shelf entries | `20` | Active entries; oldest entries retire on overflow |
| Path list and IPC frame size | `128 KiB` (`131072` bytes) | Maximum `--stdin0` input and JSON message size |
| Copy cap | `128 MiB` per file | `--stdin` input, and files on cross-volume or non-APFS local mounts |
| Total logical quota | `1 GiB` | Combined `active + retired` staged bytes |
| Source open timeout | `10 s` | Per-file open deadline before exit `4` |

## List staged items

Inspect the shelf in shelf order (newest batch first):

- `poros list`: prints a JSON array of staged filenames, such as `["one file.txt"]`, or `[]` when stopped.
- `poros list --json`: prints objects with sorted keys (`id`, `method`, `name`, `size`) and unescaped slashes:

```json
[{"id":"550E8400-E29B-41D4-A716-446655440000","method":"clone","name":"one file.txt","size":12}]
```

`method` is `"clone"` for APFS `fclonefileat` snapshots or `"copy"` for descriptor fallback copies and `--stdin` input. Neither `list` nor `list --json` exposes original paths or temporary spool paths.
- `poros list --numbered`: prints 1-based positions followed by two spaces and the JSON-quoted filename, for example `1  "one file.txt"`. Positions can shift whenever items are added, removed, or evicted.

## Copy snapshots out with `poros put`

Copy staged snapshots into a local directory without altering the shelf:

```sh
poros put 1,3,6...9 --to /path/to/export
poros put --all --to /path/to/export
poros put 1,3 --as-dir "My Export"
```

### Selection syntax

- **1-based positions and inclusive ranges:** Pass single numbers (`1`) or inclusive ranges (`6...9`) within `1...20`. Separate selectors with commas (`1,3,6...9`) or multiple arguments (`1 3`).
- **Session UUIDs:** Pass UUIDs returned by `poros list --json`. Use UUIDs in scripts and integrations so concurrent shelf changes cannot substitute a different file.
- **All items:** Pass `--all` as the entire selection (`poros put --all` or `poros put --all --to DIR`).
- **Deduplication and bounds:** Repeated selectors deduplicate automatically. Total selector tokens across arguments are capped at `256`.

### Destination rules and failure behavior

- `--to DIR` specifies an existing local directory (local mount required). Omit `--to` to copy into the CLI working directory. `--to` can appear once and requires a nonempty path.
- `--as-dir NAME` copies into a new subdirectory of the destination. Use a single directory name. Put publishes the directory after all copies succeed and fails if the name already exists.
- `poros put` outputs a JSON array of copied basenames in shelf order.
- Selected snapshots resolve against a single serialized shelf snapshot and remain on the shelf after copying.
- Before publishing any file, `poros put` verifies that the destination is local, no destination path exists, and no two selected basenames collide under the destination filesystem's naming rules (for example, case-insensitive APFS collisions).
- If another process creates a target file while `poros put` runs, exclusive rename fails without overwriting the existing file. If earlier files in the batch were already published, stderr lists `Completed files: [...]`.
- Created copies have private `0o600` permissions (clearing inherited ACLs on the temporary staging directory) and preserve `com.apple.quarantine`.

## Manage shelf visibility and lifecycle

- `poros show`: launches the paired app if stopped and opens **Transfer manifest** without stealing focus from the terminal.
- `poros hide`: hides both panels while keeping all staged snapshots on the shelf. Succeeds when stopped.
- `poros remove ID`: retires one entry using its exact session UUID from `poros list --json`. Fails with exit `2` for malformed UUIDs and exit `3` when stopped or unknown.
- `poros clear`: retires all active entries. Succeeds when stopped. Never touches original files.
- `poros quit`: asks the paired `Poros.app` to terminate via AppKit and waits up to `10 s`. Succeeds when already stopped. Quitting deletes all staged snapshots immediately and leaves original files intact. Fails with exit `5` if another `Poros.app` bundle is running or termination times out.

## Copy-only snapshot behavior

`poros add` stages CLI-owned point-in-time snapshots in a private per-user temporary directory (`DARWIN_USER_TEMP_DIR/poros/spool/`):

- **Copy-only drag contract:** Dropping a staged item provides a copy operation (`NSDragOperation.copy`) to the staged snapshot, never the original file. Recipient edits never touch your source file.
- **Metadata policy:** `com.apple.quarantine` is preserved. `com.apple.ResourceFork`, custom user-removable extended attributes, ACLs, and immutable or append BSD flags are stripped. Staged objects use read-only owner permissions (`0o400`) with a single link (`nlink == 1`).
- **Retention grace:** Removed, cleared, or evicted (`>20`) entries leave the shelf immediately and remain readable on disk for `30 s` after retirement and the end of any active drag (`activeDrags == 0`). Active drag sessions pin items until the drag ends. Normal quit deletes all staged objects immediately.

## Floating shelf and menu bar controls

Poros runs as a menu bar accessory app without a Dock icon. Its panels float across Spaces and full-screen apps without activating Poros when opened from the CLI, and honor macOS **Reduce Motion**.

- **Drag files in to stage:** Both **Transfer manifest** and the mini panel accept local regular files (`public.file-url`) and promised files (`NSFilePromiseReceiver`) from apps such as Mail, Photos, and Safari.
  - Dropped items stage off the main thread under the same rules as `poros add` (regular local files only, `<= 256` operands, `<= 20` unique items per batch/shelf, `<= 128 MiB` fallback copy cap, `<= 1 GiB` logical quota, `0o400` permissions, `com.apple.quarantine` preserved, custom xattrs/resource fork/ACL/BSD flags stripped).
  - Promised files write into a locked `0o700` spool staging directory with a `30 s` fulfillment timeout (`promiseTimeout`), are verified without following symlinks (`O_NOFOLLOW`), and clean up automatically on success, failure, cancellation, or timeout.
  - Self-drags originating from Poros and non-file payloads (such as web URLs or plain text) are rejected during drag hover. Invalid drops fail atomically without mutating the shelf and show a warning alert; explicit user cancellations stay silent.
  - Dropping files from protected folders such as **Desktop**, **Documents**, or **Downloads** onto Poros may prompt macOS's per-folder Files & Folders consent for `Poros.app`.
- **Menu bar icon:** Opens a menu with **Show mini window** (opens an empty `00` / `DROP FILES` drop target when the shelf is empty), **Open manifest**, and **Quit Poros** (`Cmd+Q`). When the mini window is visible, **Hide mini window** takes the place of **Show mini window**. Hiding keeps the staged files.
- **Mini panel (`235 × 49 pt`, bottom-left):**
  - Drop local or promised files anywhere on the mini panel to stage them.
  - Drag the mini panel body (when populated) to transfer **all** staged entries at once.
  - Click the body or the expand arrow on the right to open **Transfer manifest**.
  - Drag the grip beside the expand arrow to move the mini window. You can also **Option-drag** the body. Poros remembers the position until you quit.
  - Press `Cmd+W` while the mini panel has key focus to hide it, or, when **Transfer manifest** is open, to collapse the manifest.
  - Clearing or removing the last item from a previously populated shelf auto-hides the mini panel; an empty mini panel opened explicitly from the menu bar stays open until hidden or closed.
- **Transfer manifest (`320 pt` wide, up to 5 visible rows before scrolling):**
  - Drop local or promised files anywhere on **Transfer manifest** to stage them.
  - Drag the **POROS** header bar to move the panel.
  - Click **−** or press `Cmd+W` to collapse back to the mini panel (or hide when empty).
  - Click rows to select them (`Cmd`-click or `Shift`-click for multiple rows; `Cmd+A` selects all).
  - Drag selected rows directly from the list or from the **DRAG TO TRANSFER** bar.
  - Remove individual entries with the row **×** button or right-click **Remove from list**.
  - Click **CLEAR** to retire all entries (prompts for confirmation when more than one item is staged).
  - Press `Cmd+Q` while either panel has key focus to quit Poros.

## Exit codes and recovery

Errors go to stderr.

| Code | Meaning | Typical cause and recovery |
| --- | --- | --- |
| `0` | Success | Command completed. |
| `2` | Usage or UTF-8 error | Invalid flags, malformed selector or UUID, missing `--` before a dash filename, invalid `--stdin0` framing, or a missing or invalid `--name`. Check syntax with `poros --help`. |
| `3` | Missing path or object | Source path does not exist, shelf is empty or stopped during `put`, destination `--to` directory is missing, or `remove ID` is unknown. |
| `4` | Access denied or timeout | Unreadable source or destination permissions, or `open()` exceeded `10 s` waiting on a folder permission prompt. Grant terminal read access or check POSIX permissions. |
| `5` | Service startup, contention, or unsafe endpoint | `poros` is not paired with `Poros.app`, a copied standalone binary was invoked, another `Poros.app` bundle is running, socket permissions failed verification, or `quit` timed out. Check [Installation and lifecycle](installation.md#troubleshoot-exit-code-5). |
| `6` | Incompatible protocol version | Running GUI and CLI speak different protocol versions. Quit the running GUI (`pkill -x Poros`) and rebuild or upgrade both executables. |
| `7` | Rejected type, volume, quota, or object | Directory, special file, non-local volume, batch `>20`, operand `>256`, fallback copy or `--stdin` input `>128 MiB`, empty `--stdin` input, quota `>1 GiB`, destination collision, or Yazi `install`/`doctor` check requiring action. |
| `8` | Lost or invalid reply | Connection broke after sending the request or returned invalid framing. **Check `poros status` and `poros list` (and the `--to` directory for `put`) before retrying**, because the operation may have committed. If the item is absent or the app stopped, you can retry safely. |
