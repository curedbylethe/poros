# Pull Request #7: Migrate Poros to CLI-owned APFS snapshot staging (Protocol v3)

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5830708984` | Issue ID: `7011492661`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-14T21:11:54Z` | Updated: `2026-12-14T23:17:04Z` | Closed: 2026-12-14T23:17:04Z | Merged at: 2026-12-14T23:17:04Z
- Merge commit SHA: _null_
- Base: `curedbylethe:feat/terminal-install` @ `ceae08cce7076440fa0f36c6b481193644654870`
- Head: `curedbylethe:feat/snapshot-staging` @ `1771149cd428b46f6b003b3bef3263374e579ff9` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

Stacked on #6 (`feat/terminal-install`).

##### Summary

Migrates Poros from original-path IPC admission to Candidate E: **CLI-owned APFS snapshot staging** (Protocol v3), based on `verification/spool-probe/` and recorded evidence in `verification/decision-record.md`.

###### Key changes

- **Production staging layer (`Sources/PorosCore/Spool.swift`)**
  - Opens and validates regular local files (`O_RDONLY | O_NONBLOCK | O_CLOEXEC`, `S_IFREG`, `MNT_LOCAL`) before creating spool directories or contacting/launching the GUI, with a `10 s` open timeout (`openSourceWithTimeout`) to avoid indefinite hangs on unattended TCC prompts.
  - Stages batches under `$DARWIN_USER_TEMP_DIR/poros/spool/staging/&lt;batch-uuid&gt;/` via `fclonefileat` (`CLONE_NOFOLLOW | CLONE_NOOWNERCOPY | CLONE_NOFOLLOW_ANY | CLONE_RESOLVE_BENEATH`, omitting `CLONE_ACL`), with bounded descriptor-based copying (up to `128 MiB`) **only** on `EXDEV`, `ENOTSUP`, or `EOPNOTSUPP`.
  - Hardens staged objects to `0o400` (`nlink == 1`), clears immutable/append BSD flags via `fchflags`, strips ACLs, `com.apple.ResourceFork`, and custom xattrs, and preserves `com.apple.quarantine`. Closes all source descriptors before IPC or exit.
- **Protocol v3 & socket (`Sources/PorosCore/Protocol.swift`, `Sources/PorosCore/Socket.swift`)**
  - Replaces original caller paths on IPC with `StagedRef` (`{objectId, filename, size, method}`) and `ListedItem` (`{id, name, size, method}`).
  - Rejects incompatible v2/v3 peers with exit `6` without restarting the running service.
- **Snapshot shelf lifecycle (`Sources/PorosCore/Shelf.swift`)**
  - Off-main descriptor-relative verification (`verifyStagedObject`) and atomic `renameat` batch admission with rollback and post-move re-verification.
  - Separates logical removal (`remove`, `clear`, `&gt;20` eviction) from physical deletion using explicit `active` and `retired` states, `30 s` post-drag/retirement grace (`activeDrags == 0`), active-drag pinning, `1 GiB` logical-byte quota (`active + retired`), startup recovery under the lifetime lock, orphan sweeping, and immediate session cleanup on normal quit.
- **CLI, GUI, & Yazi (`Sources/poros/main.swift`, `Sources/QuickDrop/main.swift`, `Info.plist`, `examples/yazi/poros.yazi/main.lua`)**
  - `poros list` prints a JSON array of staged filenames; `poros list --json` outputs `[{"id", "name", "size", "method"}]` without exposing temporary spool paths or original paths.
  - Re-adding a previously staged path creates a fresh snapshot with a new UUID; directory staging is deferred (rejected with exit `7`).
  - Wires `MiniDragSource` and `ClipTableView` `NSDraggingSource` callbacks into `Shelf.beginDrag`/`endDrag`, runs a 1 s GC timer, and deletes session objects on `applicationWillTerminate`.

##### Verification

###### Automated checks (macOS 27.0.1 arm64, Swift 6.4.2, ad-hoc signed `build/Poros.app`, zero entitlements)
- `swift test`: **25/25 passed** (16 `PorosTests` + 9 `SpoolTests`).
- `CODESIGN_IDENTITY=- ./build.sh` + `codesign --verify --strict --deep build/Poros.app`: passed with zero entitlements.
- `zsh verification/install.zsh`: passed (`Installation checks passed`).
- `python3 verification/smoke.py`: passed (`CLI smoke passed`).
- `python3 verification/yazi.py` (recorder, `--live`, `--denied`, `--limit` against Yazi 26.9.1): all 4 modes passed.
- `NSPasteboard.general.changeCount` remained unchanged (`588`) before and after tests.
- `python3 verification/benchmark-spool.py`:
  - Cold-start 1 MiB (`n=3` median): `311.759 ms` (min `254.331 ms`; `spool-probe` baseline `263.185 ms`).
  - Warm `add` (`4 KiB` / `1 MiB` / `10 MiB` / `100 MiB` medians): `19.002` / `20.388` / `22.442` / `23.239 ms`; batch `20 x 1 MiB` median `36.812 ms`.
  - GUI RSS (`idle` / `20 x 1 MiB`): `63,984 KiB` / `66,336 KiB`; CLI peak RSS (`100 MiB` clone): `8,830,976 B`.
  - Cross-volume `EXDEV` 10 MiB copy (`n=5` median): `31.340 ms`.
  - Disposable `~/Desktop`, `~/Documents`, and `~/Downloads` fixtures staged via `clone` with `0o400`, `nlink=1`, exact SHA-256 parity, FDA off, and zero GUI folder grants.

###### Remaining release limitations
- **Human Appendix B native drag verification deferred:** Detailed interactive receiver filename, byte count, and SHA-256 hash capture across `verification/receiver.html`, Safari, Finder, and Mail drafts (including `Esc` cancel and `10 s` delayed reads with FDA off) was deferred by maintainer instruction and remains pending before public release claims.
- **Same-UID threat boundary:** Private `0700`/`0600` permissions isolate other macOS accounts only; same-account processes remain unauthenticated under ad-hoc signing.
- **Deferred scope:** Directory staging, remote volumes, persistent collections, and public binary distribution remain unsupported/unauthorized.


## Conversation Transcript

### Comment `7717119949` — `curedbylethe` (id `106576103`) (`2026-12-14T23:14:58Z`)

Canonical JSON: [`comments/7717119949.json`](comments/7717119949.json)

##### Plan review

Reviewed head: [1771149cd428b46f6b003b3bef3263374e579ff9](https://github.com/curedbylethe/poros/commit/1771149cd428b46f6b003b3bef3263374e579ff9)
Base: `feat/terminal-install`, merge-base `ceae08cce7076440fa0f36c6b481193644654870`

Every finding is anchored to the reviewed head. Fixes land as new commits on top of it.

###### What this change does and verdict

Migrates Poros to CLI-owned APFS snapshot staging with Protocol v3. The CLI stages source files under a private spool and sends filename-only staged references over the local Unix socket. The GUI shelf validates and admits entries atomically, pins active drags, enforces quotas and retention, and cleans spool leftovers.

Verdict: **Ship.** 0 blocking findings.

###### Acceptance criteria

No plan directory or fast-lane note matches `feat/snapshot-staging`. PR #7 has no linked closing issue and its body defines no acceptance criteria, so no criteria matrix is quoted or invented. The review proceeded against the implementation and PR claims as requested.

###### Findings

Looks good. Ship. No concrete correctness, safety, expected-load, missing-test, speed or lean failure was found after checking the protocol, socket, spool staging, shelf lifecycle, CLI, QuickDrop integration, tests, docs, and verification scripts.

Not checked: did not run `zsh verification/install.zsh`, `python3 verification/smoke.py`, `python3 verification/yazi.py`, or `verification/benchmark-spool.py`; did not reproduce the claimed benchmark timings or RSS figures, or perform native drag receipt capture.

&lt;!-- plan-review head=1771149cd428b46f6b003b3bef3263374e579ff9 --&gt;


## Inline Review Threads

_No inline review comments._
