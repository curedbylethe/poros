# Snapshot staging verification and security boundaries

Poros is derived from upstream `hnsol/clip-scylf` `97bc3b4` under the [MIT license](../LICENSE). For architecture details and the current contributor test suite, see [Architecture and security model](../docs/architecture.md) and [Contributing and verification](../docs/contributing.md). Historical research and benchmark comparisons are recorded in [decision-record.md](decision-record.md). GUI redesign deviations, generated vector assets, benchmarks, and pending manual checks are recorded in [GUI-REDESIGN.md](GUI-REDESIGN.md).

## Threat model and residual risks

Poros uses **CLI-owned APFS snapshot staging** (Candidate E, Protocol v4):

- **No original paths on GUI IPC:** The CLI validates and opens regular local (`MNT_LOCAL`) files, stages snapshots via `fclonefileat` (or bounded `128 MiB` descriptor copy on `EXDEV`/`ENOTSUP`/`EOPNOTSUPP`), hardens permissions (`0o400`, `nlink=1`, BSD flags cleared, ACLs/custom xattrs/`com.apple.ResourceFork` stripped, `com.apple.quarantine` preserved), closes source fds, and passes only `{batchId, objects: [{objectId, filename, size, method}]}` to the GUI.
- **GUI file-access boundary:** `Poros.app` stays unsandboxed with zero entitlements, zero bookmarks, no App Group, no document-open handlers, no FDA request, and no general clipboard access. For CLI `poros add`, the GUI never opens original paths. For direct user drag-in drops, `Poros.app` opens dropped local files (or receives `NSFilePromiseReceiver` files into a locked `0o700` spool directory verified with `O_NOFOLLOW`) to stage hardened snapshots; dropping from `Desktop`, `Documents`, or `Downloads` may trigger macOS's per-folder Files & Folders consent prompt for `Poros.app`. Protocol v4 IPC still carries no source paths.
- **Same-account UID risk:** Private `0700` spool/root directories and `0600` Unix sockets isolate **other** macOS user accounts only. They do **not** authenticate processes running under the same UID. Under ad-hoc signing, another process in the same user account can query `list`, copy with `put`, mutate `clear`/`remove`, stage readable files, or impersonate the server. Strong same-account authentication requires a stable team-anchored signing identity.
- **Concurrent source edits:** `fclonefileat` captures a point-in-time kernel clone; fallback `descriptorCopy` reads in `256 KiB` chunks and can observe torn bytes if the source is mutated mid-copy.
- **Unattended CLI TCC timeout:** `open()` is bounded at `10 s` so detached processes blocked on `tccd` `AUTHREQ_PROMPTING` fail closed with exit `4` instead of hanging indefinitely.
- **Retention limit:** Retired/dragged snapshots stay on disk for `30 s` after `max(retiredAt, lastDragEndedAt)` while `activeDrags == 0`. Indefinitely delayed drop recipients (>30 s after clear/remove/drag end) are not supported.

## CLI release

Put resolves selected positions or UUIDs on the same serialized shelf state used for admission and removal. The GUI opens verified snapshots read-only and passes those descriptors with `SCM_RIGHTS`. The CLI writes to the selected local directory with exclusive publication. Open descriptors survive retirement and unlink. The socket's existing same-UID trust applies to Put, so a same-account caller can request snapshot contents.

## Automated verification

Run with `Poros` stopped (`pkill -x Poros`) in an isolated graphical session:

```sh
swift build
swift test
CODESIGN_IDENTITY=- ./build.sh
codesign --verify --strict --deep build/Poros.app
zsh verification/install.zsh
python3 verification/smoke.py
python3 verification/yazi.py
python3 verification/yazi.py --live
python3 verification/yazi.py --denied
python3 verification/yazi.py --limit
python3 verification/benchmark-spool.py
```

### Baseline evidence recorded on 2026-12-14 (macOS 27.0.1 arm64, ad-hoc signing)

This snapshot reflects the initial Protocol v3 migration baseline. Current targets and test counts are tracked in [Contributing and verification](../docs/contributing.md#automated-verification-suite).

- `swift test`: **25/25 passed** (16 `PorosTests` + 9 `SpoolTests`).
- `CODESIGN_IDENTITY=- ./build.sh` + `codesign --verify --strict --deep build/Poros.app`: passed with zero entitlements.
- `zsh verification/install.zsh`: passed (`Installation checks passed`).
- `python3 verification/smoke.py`: passed (`CLI smoke passed`).
- `python3 verification/yazi.py` (recorder, `--live`, `--denied`, `--limit`): all passed on Yazi 26.9.1.
- `python3 verification/benchmark-spool.py`: passed; verified Desktop/Documents/Downloads `clone` SHA-256 parity with FDA off and zero GUI grants, 10 MiB `EXDEV` APFS DMG fallback copy, and latency/RSS metrics (section 11.3 of [decision-record.md](decision-record.md)).
- `NSPasteboard.general.changeCount` remained `588` across the full suite.

## Manual native verification

The maintainer reported that the v1.0.0 drag receipt tests passed with Full Disk Access off. Per-destination hashes were not included in that report.

Automated tests do **not** establish interactive AppKit drag-and-drop receipt in external apps. Keep Full Disk Access **off** for both terminal host and Poros, use disposable fixtures only, and record one row per attempt:

1. Open [receiver.html](receiver.html) locally in Safari (or another browser).
2. Stage disposable fixtures from `/private/tmp`, `~/Desktop`, `~/Documents`, and `~/Downloads` using `./build/poros add -- ...`, and record `shasum -a 256` on the sources.
3. Drag from the mini panel body (the count and staged-size surface), then `poros show` and drag individual/multiple rows from the expanded panel into `receiver.html`, Finder, and a disposable Mail draft (discard without sending). Verify receiver filename, byte count, and SHA-256 match the original source.
4. Test `Esc` drag cancel (confirm zero delivered files) and `receiver.html` 10 s delayed read combined with immediate `poros clear` (confirm read succeeds within the `30 s` grace window and fails after grace expires).
5. Test Space/full-screen visibility and confirm `poros hide` hides both panels without altering shelf items.
6. **Drag-in manual checks (with Full Disk Access off):**
   - With shelf empty, choose **Show mini window** from the menu bar, confirm `00` / `DROP FILES` renders, drop a local file from Finder, confirm it stages and updates the count, and press `Cmd+W` when focused to hide.
   - Drop local files (and a mixed batch) onto **Transfer manifest** and the mini panel, confirm hover highlight renders in light and dark appearances, verify `poros list --json` and `poros put` round-trip SHA-256 parity with sources, and verify editing/deleting sources afterward does not affect snapshots.
   - Drop a file from `~/Desktop`, `~/Documents`, or `~/Downloads` onto Poros to verify macOS's per-folder Files & Folders prompt (and clean alert failure if denied).
   - Drag a promised file from Mail, Photos, or Safari onto Poros, confirm staging indicator appears, snapshot commits with matching content, and `spool/staging/` has no leftover directories afterward.
   - Confirm dropping a directory shows a warning alert without mutating the shelf, and dragging an item from Poros onto itself is rejected during hover.

| OS / signer / terminal | FDA and folder consents | Location / surface | CLI exit | Drag start | Receiver / version | Name / SHA-256 / failure |
|---|---|---|---|---|---|---|
| 27.0.1 / ad-hoc / cmux | terminal enabled, GUI none | pending | pending | pending | pending | deferred by maintainer (2026-12-14) |
