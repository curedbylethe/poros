# Architecture and security model

Poros uses **CLI-owned APFS snapshot staging** (Candidate E, Protocol v4). For the historical research and benchmarks behind this design, see the [architecture decision record](../verification/decision-record.md) and [verification record](../verification/README.md).

## Component overview

| Component | Target / path | Role |
| --- | --- | --- |
| CLI | `poros` (`Sources/poros/`) | Opens and validates local sources, stages snapshots, runs `put`, and pairs with `Poros.app`. |
| Core library | `PorosCore` (`Sources/PorosCore/`) | Owns `SpoolPolicy`, `SpoolLayout`, `SpoolStager`, `Shelf`, `Put`, `Endpoint`, `Listener`, and Protocol v4 types. |
| FD shim | `PorosFD` (`Sources/PorosFD/`) | Sends and receives `SCM_RIGHTS` file descriptors with `FD_CLOEXEC` and truncation validation. |
| GUI app | `PorosGUI` (`Sources/QuickDrop/`) | AppKit-only accessory app hosting the floating panels, `DropIntake` drag-in staging, `NSDraggingSource` copy drags, and shelf lifecycle. |

## CLI-owned snapshot staging

When you run `poros add`, the CLI validates and stages every file before touching the IPC socket or launching `Poros.app`:

1. **Open and validate (`SpoolStager.openAndValidateSources`):**
   - Resolves relative paths against the CLI working directory.
   - Opens each path with `O_RDONLY | O_NONBLOCK | O_CLOEXEC` under a `10 s` per-file deadline (`openSourceWithTimeout`) so detached processes blocked on TCC `AUTHREQ_PROMPTING` fail closed with exit `4` rather than hanging.
   - Verifies with `fstat` and `fstatfs` that every descriptor refers to a regular file (`S_IFREG`) on a local mount (`MNT_LOCAL`), checks filename validity (`<= 255` UTF-8 bytes, no `/`, NUL, `.`, or `..`), deduplicates by `(st_dev, st_ino)`, and enforces `<= 20` unique files and `<= 1 GiB` total batch size.
2. **Stage batch (`SpoolStager.stageBatch`):**
   - Creates `0o700` directories under `DARWIN_USER_TEMP_DIR/poros/spool/staging/<batchUUID>/<objectUUID>/<filename>` and takes an exclusive `flock` on `<batchUUID>/.lock`.
   - Clones each descriptor with `fclonefileat` using `CLONE_NOFOLLOW | CLONE_NOOWNERCOPY` (`CLONE_ACL` omitted).
   - On `EXDEV`, `ENOTSUP`, or `EOPNOTSUPP`, falls back to `descriptorCopy`, reading in `256 KiB` `pread` chunks up to `128 MiB` (`maxCopyBytes`) and copying `com.apple.quarantine` (up to `64 KiB`). Concurrent source writes during `descriptorCopy` can yield torn bytes.
   - Hardens each staged object: clears BSD flags (`fchflags(fd, 0)`), strips `com.apple.ResourceFork` and non-quarantine user-removable extended attributes (kernel-managed `com.apple.provenance` remains where enforced), sets mode `0o400`, verifies `st_nlink == 1`, and closes all source descriptors before IPC or exit.

### Standard input

`poros add --stdin --name NAME` has no source path to open. The CLI checks the name and the paired app first, because a pipe cannot be read twice. `SpoolStager.stageStream` then sends the input descriptor through the same `descriptorCopy` and hardening steps, using sequential reads, inside a locked `0o700` batch directory. The `128 MiB` cap applies to bytes read, before each write. Oversized or empty input causes Poros to remove the batch.

The batch lock is held until the input ends, so garbage collection leaves a slow stream alone. If the CLI is killed while reading, the lock is released and the next staging sweep or GUI startup removes the partial data. The CLI cannot see the exit status of the upstream command. See [When the upstream command fails](cli-reference.md#when-the-upstream-command-fails).

## GUI drag-in snapshot staging

Users can also drag regular local files (`public.file-url`) and promised files (`NSFilePromiseReceiver`) directly onto **Transfer manifest** (`ManifestRootView`) or the mini panel (`MiniRootView`, including an empty drop target opened from **Show mini window**):

1. **Hover validation and self-drop filtering (`DropIntake.canAccept`):** Rejects drags originating from Poros (`draggingSource != nil`; drag sources also return `[]` for local context) and non-file payloads using pure pasteboard checks with zero disk I/O.
2. **Off-main local staging:** Resolves file URLs (including file reference URLs) and runs `SpoolStager.openAndValidateSources`, `SpoolStager.stageBatch`, and `Shelf.validateBatchOffMain` on a background queue, keeping `batch.lockFD` held until `Shelf.commit(.add(validated))` completes on the main queue.
3. **Promised file staging (`SpoolStager.PromiseStagingArea`):** Creates a locked `0o700` `spool/staging/<batchUUID>/incoming` directory (`flock` on `.lock`). `PromiseBatchCoordinator` waits for all `NSFilePromiseReceiver` callbacks (handling multi-file legacy receivers and enforcing `SpoolPolicy.promiseTimeout`, default `30 s`). Each delivered file is verified strictly inside the canonical `incoming` directory (`fstat` directory identity match, `fstatat(..., AT_SYMLINK_NOFOLLOW)`, regular file, owner UID, same device, `nlink == 1`) and opened with `O_NOFOLLOW` before snapshot cloning/copying and hardening. Temporary receive files are cleaned up on success, failure, cancellation, or timeout; crashed batches are swept by `Shelf.sweepStagingOrphans()` (traversal `maxDepth: 32`).
4. **Error reporting:** Invalid drops fail atomically without mutating the shelf and show a warning alert. Explicit user cancellation (`NSCocoaErrorDomain` / `NSUserCancelledError`) fails silently.

## Shelf lifecycle and garbage collection

`Shelf` manages three explicit object states:

1. **`staged` (pending admission):** A worker validates every object in the batch off the main queue (`Shelf.validateBatchOffMain`), checking descriptor-relative directory ownership (`0o700`), `0o400` mode, `nlink == 1`, clear immutable/append BSD flags, single-entry object directories, non-zero byte readability (`pread`), and matching `(dev, ino, birth, size)` metadata (`VerifiedObjectMeta`).
2. **`active` (on shelf):** `Shelf.commitAdd` verifies the `1 GiB` logical quota (`activeBytes + retiredBytes`), atomically moves each object directory into `spool/objects/<objectUUID>/` via `renameat` (rolling back on any failure), re-verifies post-move metadata, prepends the new items, and retires any entries beyond `20`.
3. **`retired` (grace window):** Removed, cleared, or evicted items move to `retired` and stay on disk for `30 s` after `max(retiredAt, lastDragEndedAt)` while `activeDrags == 0`. `NSDraggingSource` callbacks (`beginDrag` / `endDrag`) pin dragged items until the drag session ends.

Garbage collection and cleanup run at four points:

- **Startup recovery:** Under the lifetime lock, `Shelf.startupRecovery` removes leftover `spool/objects/` entries and dead `spool/staging/` batches (`5 s` lockless grace for batches missing `.lock`).
- **1-second timer:** `AppDelegate` calls `sweepRetired()` and `sweepStagingOrphans()` every second.
- **Lost reply cleanup:** When `poros add` exits `8` (lost reply), the CLI releases `.lock` without deleting the staging directory so the GUI can safely recover or sweep it later without racing admission.
- **Shutdown cleanup:** `applicationWillTerminate` calls `Shelf.shutdownCleanup()` to unlink all staged and retired objects immediately on **Quit Poros**, `poros quit`, `SIGTERM`/`SIGINT`, or when `DispatchSourceFileSystemObject` detects that the running `Poros` binary was deleted, renamed, or revoked.

## Local IPC (Protocol v4)

The CLI and GUI communicate over a private Unix domain stream socket at `DARWIN_USER_TEMP_DIR/poros/ipc` (`0o600` socket inside a `0o700` root directory):

- **Framing and bounds:** Each connection carries one 4-byte big-endian length prefix followed by UTF-8 JSON with no embedded NULs (`128 KiB` max frame). Requests and replies carry `v: 4` and a per-request `token` UUID. Frame and FD transfers have `4 s` deadlines. `Listener` bounds concurrency to `8` workers and replies with `busy: true` when saturated.
- **Launch serialization and pairing:** `PorosGUI` sets `umask(0o077)` before binding and holds `ipc.lock`. The CLI serializes cold starts with `ipc.launch`, launches its paired `Poros.app` with `allowsRunningApplicationSubstitution = false` (non-activating, excluded from recent items), and bounds startup/connect polling at `6 s`.
- **No original or destination paths on wire:**
  - `add` sends `{batchId, objects: [{objectId, filename, size, method}]}`.
  - `list` returns `[{id, name, size, method}]`.
  - `put` sends `{selection}` and receives `items`, `count`, and one `SCM_RIGHTS` control message carrying verified read-only descriptors (`PorosFD.c` sets `FD_CLOEXEC` and rejects truncated or unexpected descriptors). Open descriptors keep snapshots readable even if retired or unlinked while copying.
- **CLI-side publication (`Put.copy`):** The GUI never sees destination paths. The CLI opens the local `--to` directory, creates a temporary `0o700` staging directory, clears inherited ACLs (`acl_set_fd`), opens `0o600` placeholders (`O_CREAT | O_EXCL | O_NOFOLLOW`) to detect filesystem-level name conflicts, copies data via `fcopyfile(..., COPYFILE_DATA)`, preserves `com.apple.quarantine`, and publishes files via `renameatx_np(..., RENAME_EXCL)`.
- **Strict version check:** Version mismatches fail with exit `6` without restarting the running GUI. Only connection establishment retries; request writes and replies never auto-retry.

## Security boundaries and residual risks

- **GUI file-access boundary:** `Poros.app` runs unsandboxed with zero entitlements, no App Sandbox, no Full Disk Access, no security-scoped bookmarks, no App Group, and no general clipboard access. For CLI `poros add`, the GUI never opens original paths. For direct user drag-and-drop into Poros, `Poros.app` opens the dropped files (or receives promised files) locally to stage snapshots; dropping from **Desktop**, **Documents**, or **Downloads** may trigger macOS's standard per-folder Files & Folders consent prompt for `Poros.app`. Protocol v4 IPC still accepts no source paths, so same-UID socket clients cannot ask `Poros.app` to open arbitrary paths.
- **Peer checks:** Both ends check peer UID via `getpeereid`. The CLI also inspects `LOCAL_PEERPID` via `NSRunningApplication` to verify the server matches its paired `Poros.app` bundle ID and executable path.
- **Same-UID residual risk:** Filesystem modes (`0o700`/`0o600`) and UID checks isolate **other** macOS user accounts only. Under ad-hoc signing (`local.poros` with no team identifier), another process running as your user can query `list`, copy staged bytes with `put`, mutate the shelf, stage readable files, or impersonate the server. Do not use Poros for untrusted multi-tenant code inside the same account.
