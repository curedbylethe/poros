# Poros file authority and local IPC decision record

Status: Candidate E adopted for production migration on `feat/snapshot-staging` (Protocol v3); Appendix B human native drag hash capture deferred by maintainer instruction (2026-12-14).
Date: 2026-12-14.
Revision reviewed: `feat/snapshot-staging` (branched from `feat/terminal-install` PR #6 `ceae08c` with `fd5fa48`).
Host: macOS 27.0.1 (26A434), Darwin 27.0.0, arm64 T8103, Swift 6.4.2,
Xcode 27.2 SDK, graphical Aqua session.
License: MIT (unchanged).

This record resolves the research questions in issue #1 with evidence. It
does not authorize a production protocol rewrite or public binary
distribution. Where this record says observed, the command or fixture is
reproducible from the files under `verification/authority-probe/` and the
method in section 2. Untested behavior is listed as unverified.

## Decision summary

The production access and trust gate is **not passed** for the current
production architecture. Three findings block a production claim on the
reference-only baseline:

1. A sandboxed GUI cannot read a path passed only through the current socket.
   Launch Services document-open grants read access to opened URLs, including
   descendants of an opened directory, and the 2026-12-14 follow-up confirmed
   it reads Desktop, Documents and Downloads without FDA with exact hashes
   under a signed-ad-hoc sandboxed probe. Delivery grouping is not a batch
   guarantee and the sender is not authenticated. Native drag-out from the
   current unsandboxed path-only GUI still fails for protected paths; the
   automated probe drag-out hash check remains manual/unverified.
2. The current unsandboxed UID-only socket lets any same-account process list
   paths, probe path existence and permission, mutate the shelf, and
   impersonate the server. Bundle id and adjacent bundle path checks do not
   authenticate code.
3. No signing identity is installed on the test host, and an ad-hoc signature
   has only a CD hash designated requirement. Ad-hoc App Group access failed
   with `EPERM`. Strong peer authentication requires a stable signed identity
   that was not available for validation.

**2026-12-14 CLI-owned APFS snapshot staging evaluation (`verification/spool-probe/`):**
Evaluating a revised copy-only delivery contract (`NSDragOperation.copy`)
showed that CLI-owned `fclonefileat` staging under `DARWIN_USER_TEMP_DIR`
allows an unsandboxed, zero-entitlement, zero-TCC GUI to admit and expose
disposable Desktop, Documents and Downloads fixtures with exact SHA-256 hashes
without Full Disk Access, additional GUI folder permissions, security-scoped
bookmarks, App Groups, or paid signing credentials. Automated security,
APFS copy-on-write storage, cross-volume/non-APFS fallback, and lifecycle
experiments passed (section 10), while two boundaries remain critical:
(a) private directory/socket permissions (`0700`/`0600`) isolate other accounts
only and do **not** authenticate same-UID processes, and (b) interactive native
drag-and-drop receipt into `verification/receiver.html`, Safari, Finder, and Mail
drafts remains manual/unverified (Appendix B).

Keep the current unsandboxed path-only socket for disposable local experiments
only. Do not modify production sources, send capabilities over the UID-only
socket, or deploy either candidate until the maintainer approves the product
contract, lifecycle/threat policy, and interactive native drag hashes.

Maintainer-reported manual evidence (2026-12-14, not an automated receipt
claim): with cmux NIGHTLY Full Disk Access off and Files and Folders access to
Desktop, Documents and Downloads on, Poros unsandboxed and without a visible
privacy entry, those protected paths were admitted without prompts, native
drag-to-recipient failed, and `/private/tmp` transfer succeeded. Recipient
content hashes were not captured. Automated follow-up below found the failing
admission check and a sandboxed document-open read path that works without
FDA; native drag hash verification remains manual.

## 1. Current threat model

### Assets and authority

- File paths and names on the shelf.
- File bytes and directory descendants reachable through paths or scoped URLs.
- User intent to drag a specific snapshot of shelf entries into a recipient.
- Local socket integrity, shelf state, and process identity.

### Trust assumptions and boundaries

- Different macOS accounts are isolated by normal filesystem permissions and
  the per-user runtime directory. The implementation checks owning user, file
  type, mode, and peer UID (`getpeereid`) in `Sources/PorosCore/Socket.swift`.
- The same-account boundary is not trusted. A process running as the same user
  can connect to the socket directly. The CLI's peer PID check in
  `Sources/poros/main.swift` runs only in the CLI; the GUI does not verify the
  client's code signature or identity beyond peer UID.
- The GUI is unsandboxed and has its own TCC and POSIX authority. Paths sent by
  the CLI convey no terminal permissions. A client can ask the GUI to admit a
  path the terminal cannot read, making the GUI a potential confused deputy
  when its folder or FDA authority is broader.
- The built app is ad-hoc signed on this host (`codesign -dv`: identifier
  `local.poros`, no TeamIdentifier, designated requirement only a CD hash).
  `security find-identity -v -p codesigning` reported 0 valid identities.
  An ad-hoc signer can produce another bundle with the same bundle identifier
  and executable name; path and identifier matching are not signer proof.

### Current mitigations

- Private runtime directory is created or checked as owner-only `0700`; socket
  is owner-only `0600`; lifetime lock and stale-socket checks avoid split
  shelves and unsafe cleanup.
- Both ends check peer UID; the CLI additionally checks the server PID's bundle
  identifier and adjacent bundle path. Launch Services application substitution
  is disabled for CLI startup.
- The GUI validates complete batches before commit, resolves symlinks with
  `realpath`, rejects non-local volumes with `MNT_LOCAL`, rejects special file
  types, checks read access, deduplicates, and caps entries at 20.
- The drag sources snapshot items and revalidate before starting a drag. Files
  are not copied, modified, or persisted. The general clipboard is not polled
  or required. No FDA request or bypass exists.

### Threats and observed status

| Threat | Status on current transport |
| --- | --- |
| Other-account socket client | Blocked by normal permissions and UID check in code; cross-account run was not executed in this pass. |
| Same-account shelf disclosure and mutation | **Observed**: raw Python client listed staged paths and cleared the shelf without using the CLI. |
| Same-account path existence/access probing | **Observed**: raw `add` requests returned error 3 for missing path and error 4 for mode-000 path with `failedIndex`. |
| Same-account server impersonation | **Observed**: an ad-hoc bundle with bundle id `local.poros` and executable `PorosGUI` was accepted by the CLI beside it; `list` returned server-supplied fake path and exit 0. |
| Confused deputy via broader GUI authority | Unresolved by design while GUI is unsandboxed and clients are UID-only. |
| Malicious staged item replacement or race | Current code revalidates device, inode, and birth time before drag, but no promise is race-free. Sandbox experiment showed same-path regular-file replacement remains readable under a document-open grant; symlink swap to an unapproved target was denied. |
| Native recipient disclosure or silent failure | Unverified interactively; CLI metadata admission is not recipient content receipt. |
| Protected-folder TCC behavior | Unverified; TCC database was unreadable and FDA state was not confirmed. |

## 2. Experimental methodology and reproducible fixtures

All probes used `/private/tmp/poros-authority-probe`, outside the repository,
and disposable data. No user files were read or modified. No Full Disk Access
or other privacy permission was granted, reset, or bypassed. TCC state itself
could not be inspected: `~/Library/Application Support/com.apple.TCC/TCC.db`
was absent or unreadable from this shell.

Fixtures:

```sh
D=/private/tmp/poros-authority-probe
rm -rf "$D"; mkdir -p "$D/Probe.app/Contents/MacOS" "$D/folder"
printf 'sandbox probe fixture\n' > "$D/fixture.txt"
printf 'one fixture\n' > "$D/one file.txt"
printf 'two fixture\n' > "$D/two-文.txt"
printf 'child\n' > "$D/folder/child.txt"
ln -s "$D/one file.txt" "$D/link.txt"
printf 'denied\n' > "$D/denied.txt"; chmod 000 "$D/denied.txt"
shasum -a 256 "$D/fixture.txt" "$D/one file.txt" "$D/two-文.txt" "$D/folder/child.txt"
```

Observed fixture identity:

| Fixture | Bytes | SHA-256 |
| --- | ---: | --- |
| `fixture.txt` | 22 | `b225ffa99ac74cada4f40c50463780401849774c9ae4d96edfb74567d3ec150b` |
| `one file.txt` | 12 | `ce62dc15a0a6f51a5664976ab76b2055a8ed7c2a6828aaf6afa1d27e6ad54e0a` |
| `two-文.txt` | 12 | `158cd10d823f74556cdfa53ccbcdf46d2d87b475cf4dd59626ef32ea0024b345` |
| `folder/child.txt` | 6 | `2fa14f53e6b15cac9ac77846c7be87862c2a7e9ec0c6cea319db939317f126ed` |
| `denied.txt` | 7 | not readable (mode 000) |
| `link.txt` | symlink | points to `one file.txt` |

Probe app and launcher sources are retained under
`verification/authority-probe/`: `probe.swift`, `launcher.swift`,
`Info.plist`, `entitlements-sandbox.plist`,
`entitlements-readonly.plist`, `entitlements-app-group.plist`, and
`fake-server.swift`.

Build the sandbox probe ad-hoc:

```sh
cd /Users/curedbylethe/Documents/Programming/poros
cp verification/authority-probe/Info.plist "$D/Probe.app/Contents/"
swiftc -O verification/authority-probe/probe.swift \
  -o "$D/Probe.app/Contents/MacOS/AuthorityProbe" \
  -framework AppKit -framework CryptoKit
codesign --force --sign - \
  --entitlements verification/authority-probe/entitlements-sandbox.plist \
  "$D/Probe.app"
swiftc -O verification/authority-probe/launcher.swift -o "$D/launcher" \
  -framework AppKit
```

`probe.swift` supports:

- direct execution `--read PATH`, including `lstat`, existence, scoped access,
  read bytes/SHA-256, stop access, container paths, and directory listing;
- `--resolve BOOKMARK` to resolve and start/stop access in a fresh process;
- `--serve SOCKET_PATH` to bind a Unix socket from inside the sandbox;
- `--send APP_PATH PATH...` to call `NSWorkspace.open` from inside the sandbox;
- app-delegate logging of Launch Services `application(_:open:)` URLs into
  the app container's `Data/probe.log`, saving security-scoped bookmarks under
  `Data/Documents/`, and optional delayed re-read when `PROBE_WATCH` is set.

Document-open delivery was exercised with:

```sh
"$D/launcher" "$D/Probe.app" "$D/one file.txt" "$D/two-文.txt"
open -n -g -a "$D/Probe.app" --env PROBE_WATCH=1 \
  --stdout "$D/open-out.txt" --stderr "$D/open-err.txt" "$D/watch.txt"
```

The unsandboxed prototype was tested with `./build.sh`, `swift test` (15 tests
passed), direct CLI admission calls, and a raw same-account Python socket
client sending 4-byte big-endian length-prefixed JSON frames to
`$(getconf DARWIN_USER_TEMP_DIR)/poros/ipc`.

## 3. Observed results and unverified cases

### Sandboxed filesystem access

- Direct exec with `com.apple.security.app-sandbox` only:
  `fileExists` and `lstat` succeeded for the ordinary fixture, including on
  `/private/tmp`, but `startAccessingSecurityScopedResource()` returned
  `false` and data read failed with `NSCocoaErrorDomain 257`,
  `NSPOSIXErrorDomain 1` (`Operation not permitted`). Bookmark creation failed
  with "Could not open() the item".
- Direct exec with sandbox plus
  `com.apple.security.files.user-selected.read-only`: the same arbitrary path
  read still failed with `EPERM`. The entitlement alone does not grant a path
  passed by argv or socket.
- Document-open via Launch Services delivered the URL to
  `application(_:open:)`; `startAccessingSecurityScopedResource()` returned
  `true` and the app read the exact 22 bytes and SHA-256 hash. This worked
  both with sandbox-only entitlements and with sandbox plus read-only
  `user-selected` entitlement. A read of the same fixture at launch before the
  open event failed, so the extension is tied to supplied URLs, not the whole
  filesystem.
- An opened directory granted listing and reading its child:
  `dir children=1 names=["child.txt"]`, child read 6 bytes with the expected
  hash. Directory grants therefore cover descendants.
- A mode-000 file was still delivered to `application(_:open:)` and
  `startAccessingSecurityScopedResource()` returned `true`, but content read
  failed with `EACCES` (POSIX error 13). The sandbox extension does not
  override POSIX file permissions.
- A symlink in an open batch was delivered as its resolved target path
  (`one file.txt`), not as the symlink path.
- Multi-file delivery was not stable: one fresh launch received a single
  event with both ordinary files in order; a later multi-item request to a
  running app arrived as separate open events with different grouping. Code
  must not infer atomic batch boundaries or ordering from document-open
  events.

### Security-scoped bookmarks and lifetime

- A bookmark saved from a document-open URL under sandbox plus read-only
  entitlement (728 bytes for the file, 656 bytes for the directory) resolved
  in a fresh process with the same app not running: `resolve ok stale=false`,
  path correct, `startAccessingSecurityScopedResource() == true`, exact bytes
  read. After `stopAccessingSecurityScopedResource()`, the next read failed
  with `EPERM` (`NSCocoaErrorDomain 257`). Access therefore needs an explicit
  start/stop lifetime around shelf/drag use.
- After ad-hoc re-signing the same bundle id (added a resource, changing the
  CD hash), the existing bookmark still resolved and read successfully on this
  host. This was one ad-hoc experiment; it is not proof of bookmark durability
  across identities, teams, upgrades, or other OS builds.
- Rename behavior: after moving the original file, resolving the bookmark
  returned `stale=true` with the updated path and the same inode, and read the
  original bytes. After replacing the file at the moved path or deleting it,
  bookmark resolution failed with "The file doesn't exist." The bookmark
  follows the original inode, not a replacement at the same path.
- Document-open implicit scope behavior differs: after calling
  `stopAccessingSecurityScopedResource()` on the event URL, reading still
  succeeded in the same process. The implicit Launch Services grant was not
  revoked by that call in this experiment.

### Replacement and symlink races

- With `PROBE_WATCH`, after initial open of a regular file the fixture was
  atomically replaced at the same path with a different inode and bytes.
  The delayed read succeeded under the open grant and returned the new bytes
  (len 11, new SHA-256). The implicit extension is path-based for regular-file
  replacement, not inode-pinned.
- Replacing the opened path with a symlink to another ordinary fixture caused
  the delayed read to fail with `EPERM` (257): the extension did not authorize
  traversal to the unopened target. Validation must still reject changed
  identity before drag; this does not make staged items race-free.

### Sandbox IPC and endpoint discovery

- Inside the sandbox, `confstr(_CS_DARWIN_USER_TEMP_DIR)` returned the
  container path
  `/Users/curedbylethe/Library/Containers/org.poros.AuthorityProbe/Data/tmp/`,
  not the terminal runtime directory
  `/var/folders/13/j7tlf4xn5r1c6nhw_xy7mk6w0000gn/T/`.
- The sandboxed probe bound a Unix socket inside its container tmp directory
  (`bind => 0`, mode 0600). An unsandboxed host client connected to that
  container socket and received an echo reply. Binding the real user temp
  path from inside the sandbox failed with `errno=1` (`EPERM`). The current
  `Endpoint` path calculation would make the sandboxed GUI and unsandboxed CLI
  disagree about the socket path.
- A sandboxed sender calling `NSWorkspace.open` for another app failed with
  `NSCocoaErrorDomain 256`, underlying `NSOSStatusErrorDomain -54`
  (`permErr: permissions error (on file open)`). The terminal CLI that starts
  the GUI must remain unsandboxed, or use a different handoff.
- An ad-hoc signed app with app-sandbox plus
  `com.apple.security.application-groups` set to
  `group.org.poros.AuthorityProbe`: `containerURL` returned
  `/Users/curedbylethe/Library/Group Containers/group.org.poros.AuthorityProbe`,
  but writing a file there failed with `NSCocoaErrorDomain 513`,
  `NSPOSIXErrorDomain 1` (`EPERM`). The ad-hoc group entitlement was not a
  usable shared container. No signed team identity was available to test the
  intended configuration.

### Current unsandboxed prototype and same-account tests

- CLI admission (metadata only; no recipient content verified): symlink
  `link.txt` was accepted and `list` displayed the resolved path
  `/private/tmp/poros-authority-probe/one file.txt`; `folder` was accepted;
  mode-000 `denied.txt` exited 4; missing `nope` exited 3. `status` showed
  `running 0` after clear.
- Raw same-account Python socket client, without the CLI binary:
  - `list` returned `paths: ["/private/tmp/poros-authority-probe/fixture.txt"]`
    and its id.
  - `add` of a nonexistent path returned `error: 3`, `failedIndex: 0`.
  - `add` of the mode-000 path returned `error: 4`, `failedIndex: 0`.
  - `clear` returned count 0 and the next `list` had no paths.
  This bypassed the CLI's peer-bundle verification because the GUI accepts
  any same-UID client.
- Synthetic same-account impostor: an ad-hoc app at disposable
  `/private/tmp/poros-fake-adj/ClipScylf.app` with Info.plist bundle id
  `local.poros` and executable `PorosGUI` ran `fake-server.swift`, bound the
  real user socket, and answered requests. The CLI copied beside it was
  accepted as a peer; `list` printed
  `["/private/tmp/fake-server-trusted"]` with exit 0 and `status` printed
  `running 1` with exit 0. Matching bundle id/path is not signer verification.

### Platform APIs inspected

- SDK header `sys/un.h` exposes `LOCAL_PEERTOKEN` (0x006) for retrieving the
  peer audit token; Security.framework exposes
  `SecCodeCopyGuestWithAttributes` and `kSecGuestAttributeAudit`.
- SDK header `xpc/connection.h` exposes
  `xpc_connection_set_peer_code_signing_requirement` for macOS 12 and later.
  XPC can enforce a code-signing requirement on a connection, but the
  requirement must be anchored to a real signing identity/team; ad-hoc code
  has only a CD hash designated requirement and is not a stable authenticator.
- `codesign -d -r- build/ClipScylf.app` printed only
  `# designated => cdhash H"08c3922810f64660fc1650d44bee1462a6969454"`.

### Protected file handoff experiment (2026-12-14)

Maintainer-reported interactive evidence (recorded separately from automated
results; no recipient hash verification yet):

- cmux NIGHTLY Full Disk Access disabled; cmux NIGHTLY Files and Folders
  access enabled for Desktop, Documents and Downloads.
- Poros unsandboxed, with no visible entry in either privacy section.
- Desktop, Documents and Downloads files were admitted without permission
  prompts; native drag-and-drop into another application failed.
- A disposable `/private/tmp` file transferred successfully.
- Recipient content hashes were not independently verified.

Automated follow-up on the same host (macOS 27.0.1, arm64, Xcode 27.2 SDK)
used disposable protected fixtures:

```sh
printf 'poros-desktop-fixture\n' > "$HOME/Desktop/poros-probe-desktop.txt"
printf 'poros-documents-fixture\n' > "$HOME/Documents/poros-probe-documents.txt"
printf 'poros-downloads-fixture\n' > "$HOME/Downloads/poros-probe-downloads.txt"
mkdir -p "$HOME/Documents/poros-probe-dir"
printf 'protected child\n' > "$HOME/Documents/poros-probe-dir/child.txt"
shasum -a 256 "$HOME/Desktop/poros-probe-desktop.txt" \
  "$HOME/Documents/poros-probe-documents.txt" \
  "$HOME/Downloads/poros-probe-downloads.txt" \
  "$HOME/Documents/poros-probe-dir/child.txt"
```

Hashes observed: desktop `72d7af73e0a980ee7185d335cdd67939f7b846eff089287b6950e95c05aae3ae`
(22 bytes), documents `d481ba0a2e13539741e5529d56048a9997265d1d37b4c670aa76bfb658d8f7a3`
(24 bytes), downloads `8879ec7ce960ed34b9e261c79b6d038509e831459f1363883cef201a73d8b002`
(24 bytes), protected child `d5c07c5e3151851390dc89114179e4a7fbfc1170c4a52e6225f9d163cfda8a65`
(16 bytes).

Build and exercise the probe:

```sh
./verification/authority-probe/build-probe.sh \
  /private/tmp/poros-authority-probe/build-sandbox \
  ./verification/authority-probe/entitlements-readonly.plist
./verification/authority-probe/build-probe.sh \
  /private/tmp/poros-authority-probe/build-unsandboxed
```

#### Why admission and drag validation passed while delivery failed

`Sources/PorosCore/Shelf.swift:123` uses `access(path, R_OK)` (plus `X_OK` for
directories) in `ClipItem.init`. `ClipItem.available` re-runs that constructor
inside the GUI, and `QuickDrop` `canOffer` only checks `available` plus
identity metadata. It never opens file contents before starting an
`NSDraggingItem` with `item.url as NSURL`.

`access(2)` is not a content-read or TCC-enforcement test on this host. In a
TCC-restricted process, the reproducibility helper
`verification/authority-probe/access-check.swift` observed:

```text
path=/Users/.../Desktop/poros-probe-desktop.txt lstat=0 access=0 accessErrno=1 open=error openErrno=1
path=/Users/.../Documents/poros-probe-documents.txt lstat=0 access=0 accessErrno=1 open=error openErrno=1
```

The same helper in the terminal host with Files and Folders access printed
`open=ok read=22` and `open=ok read=24`. Thus admission and drag validation
accepted metadata/access flags even where actual `open` was denied. Under the
sandbox, launch-only path checks were stronger (`access=-1 errno=1`, open
`EPERM`, Data read `NSCocoaErrorDomain 257`), but sandbox path-only ingestion
still cannot read content.

#### Document-open delivery, cold and warm

Using the sandboxed Probe app (`com.apple.security.app-sandbox` plus
`com.apple.security.files.user-selected.read-only`, `CFBundleDocumentTypes`
`public.item` Viewer) and `launcher send` with `NSWorkspace.open(_:withApplicationAt:configuration:)`,
`activates=false`, `addsToRecentItems=false`,
`allowsRunningApplicationSubstitution=false`:

- Cold multi-file delivery (`launcher send Probe.app Desktop Documents Downloads`):
  one `application(_:open:)` event with `count=3`, order preserved. All three
  protected paths reported `fileExists=true`, `fmIsReadable=true`,
  `access(R_OK)=0`, `posixOpenRead ok`, `Data` read `ok` with the exact hashes
  above, and `startAccessingSecurityScopedResource=true`. Frontmost stayed
  `com.cmuxterm.app.nightly`; app `active=false`. `reply=success` was logged.
  The later launch-time default `/private/tmp/poros-authority-probe/fixture.txt`
  check remained denied (`EPERM`), proving the grant was scoped to the opened
  URLs rather than all paths.
- Warm delivery to the same PID produced a second `open` event with `count=2`
  and preserved order; `active=false` and frontmost unchanged. Sender
  completion fired before the receiver's `open` handler and `reply` logged.
- Exact bundle selection: with a running `Decoy.app` copy using the same bundle
  identifier from another path, `launcher send Probe.app` launched the exact
  `Probe.app` path (PID logged by `send_result`); the decoy did not receive
  the event.
- Path-only sandbox test (`launcher launch Probe.app --reply success --launch-check Desktop Documents Downloads`):
  all three protected paths showed `fmIsReadable=false`, `access(R_OK)=-1`,
  `posixOpenRead error errno=1 Operation not permitted`, and read error
  `NSCocoaErrorDomain 257`/`EPERM`. Document-open delivery is therefore the
  source of read authority, not the path argument.
- Directory delivery of `~/Documents/poros-probe-dir`: listing showed
  `child.txt`; child read matched `d5c07c...` (16 bytes). Directory grants
  cover descendants.
- Cold/warm open event reached `application(_:open:)` even when logged before
  `applicationDidFinishLaunching`; handlers must tolerate either ordering.

#### Admission acknowledgment, cancellation, replacement and lifetime

- No OS admission acknowledgment exists in this path. `NSWorkspace` send
  completion returned `error=nil` about 0.3–0.5 s before the receiver logged
  its `open` event and `reply`. With `--reply cancel`, the sender still saw
  `send_result ... error=nil`; cancellation/failure reply is not propagated to
  the sender. CLI must not treat Launch Services sender completion as shelf
  admission or content-read success.
- Warm `--watch` probe opened `~/Documents/poros-probe-replace.txt` containing
  `v1\n` (hash `2d27fbdf...`). After 1 s an atomic rename replaced it with
  `v2-new\n` (new inode, hash `c39cbfdf...`). The delayed read after 4 s
  succeeded with the new hash: the implicit document-open grant follows the
  path across regular-file replacement rather than pinning the original
  inode.
- `afterStop` read still succeeded while the receiving process remained alive:
  `stopAccessingSecurityScopedResource()` did not revoke the implicit
  document-open extension. Relaunching without a document-open event denied
  path-only reads again. Process exit ends the grant (observed via fresh
  launch-only denial).
- Probe bookmarks saved during open events resolved in a fresh sandboxed
  process: `resolve ok stale=false`, `startAccessingSecurityScopedResource=true`,
  protected local read matched the source hash, and after stop access failed
  `EPERM`. Bookmarks are persistent capabilities if written to disk; current
  constraints forbid production persistence. Probe bookmark files are
  experimental artifacts under the container `Data/Documents` directory.

#### Launch Services sender is not authenticated

A launchd job whose shell could not read Desktop (`cat` failed; `access-check`
showed `open=error errno=1`) ran:

```sh
launchctl submit -l poros-send-unpriv -- /bin/zsh -c \
  "$PWD/build-sandbox/launcher send $PWD/build-sandbox/Probe.app $HOME/Desktop/poros-probe-desktop.txt > /tmp/launchctl-send.txt 2>&1"
```

The sandboxed receiver still received the document-open event and read the
Desktop file with hash `72d7af...` via the granted extension, with no user
interaction observed in the probe. Launch Services grants the receiver access
from the URL regardless of the sender's own content permission. Therefore
document-open receipt is not sender authentication and any same-account
process can attempt to inject a document-open grant for a path; exact bundle
selection limits the target app, not the sender or user intent. Treat this as
an authority-injection/confused-deputy decision for maintainer review, not as
an authenticated handoff.

#### Native drag-out probe and remaining manual check

`probe.swift --drag` now shows a nonactivating floating panel with one
`NSDraggingItem(pasteboardWriter: url as NSURL)` row per delivered URL, retaining
the security-scoped access while the panel is present and logging
`drag_start`/`drag_end`. Automated no-drag check confirmed `event=drag_panel`
with `active=false` and frontmost unchanged. Native drag from this sandboxed
doc-open probe to `verification/receiver.html` with receiver SHA-256 comparison
has not yet been performed manually; see Appendix A step 9. Do not claim
native transfer success until receiver hashes match.

### Unverified cases

These are not claimed as passing:

- Maintainer-reported native drag/drop from the unmodified GUI's mini and
  expanded surfaces into another application: protected Desktop, Documents and
  Downloads paths were admitted without prompts and failed to transfer;
  `/private/tmp` transfer succeeded. Recipient filenames, byte counts, and
  SHA-256 hashes, and behavior after CLI exit, were not independently captured.
  Safari/`verification/receiver.html`, Finder, Mail drafts, Teams drafts, and
  actual recipient bytes remain unverified.
- Automated document-open probe reads of Desktop, Documents and Downloads
  succeeded without FDA and with exact hashes; TCC database and current FDA
  state remained uninspectable, and external/removable volumes and denied TCC
  prompt behavior remain untested.
- Interactive cancelled, delayed, missing, renamed, deleted, replaced, or
  multiple-file drops into a real drag recipient; directories and symlinks in
  native drag recipients; directory descendant disclosure in a real
  recipient. The probe only exercised document-open content reads and a
  non-drag panel scaffold.
- Actual content reads performed by the unmodified PorosGUI process: code
  inspection shows only metadata/access checks, while the TCC `access` versus
  `open` divergence was reproduced with a separate helper.
- Sandboxed probe native drag/drop recipient content access and hash
  verification; whether recipients receive usable access to sandboxed source
  URLs without their own permission/consent. Native drag from the probe panel
  to `receiver.html` remains manual step 9.
- Explicit `NSOpenPanel` user selection, signed App Group with Apple
  Development or Developer ID, notarization, clean-account install, and
  signed XPC or `LOCAL_PEERTOKEN` enforcement.
- Cross-account socket connection rejection by runtime execution; only code
  inspection and same-account behavior were exercised.
- macOS 13 and macOS 27.2 behavior; only macOS 27.0.1 was tested.

## 4. Comparison of candidate architectures

| Candidate | Evidence and strengths | Limits / blockers | Disposition |
| --- | --- | --- | --- |
| Current unsandboxed GUI + path-only UID socket | Terminal-first, no GUI permission prompt for ordinary files, existing drag snapshot/revalidation works; no FDA required by design; `access`/metadata admission matches CLI but is not content access. | Maintainer observed protected Desktop/Documents/Downloads admitted without prompts then native drag failed; `/private/tmp` transfer succeeded; recipient hashes not captured. `access(R_OK)` returned 0 while `open` failed `EPERM` in a TCC-restricted process. Same-account list/probe/clear/impersonation observed; no signer auth under ad-hoc; GUI can be confused deputy. | Local prototype only unless maintainer explicitly accepts risks and completes matrix. |
| Unsandboxed GUI + manually granted per-folder Files and Folders authorization | Maintainer enabled Files and Folders for cmux; no prompt seen; simple per-folder user setting exists in Privacy settings. | Reported protected drag still failed; Poros had no privacy entry; not CLI-first or reproducible, requires manual System Settings changes; no programmatic request for granular folder grant. | Not a viable CLI-first architecture; environment fact only unless explicitly approved. |
| Sandboxed GUI + path-only socket | Sandbox metadata checks work; container socket works from unsandboxed host. | Arbitrary path content read fails EPERM; `confstr` endpoint path differs; App Group failed under ad-hoc; no authority transfer through socket. | Reject as complete architecture; cannot fulfill terminal-first staging without another grant mechanism. |
| Sandboxed GUI + `user-selected.read-only` + document-open handoff | Automated 2026-12-14 probe: cold/warm NSWorkspace document-open reads Desktop, Documents, Downloads with exact hashes without FDA; directories grant descendants; exact app bundle selection works; focus preserved. Path-only launch denied, proving grant source. | Document-open sender unauthenticated and any same-account process can inject grant for a path; no OS admission/cancel ack (sender nil error before receiver reply); implicit grant follows path across regular-file replacement and is not revoked by `stopAccessing`; native drag from doc-open panel not yet manually hashed; same-account socket auth/signed App Group unsolved; `CFBundleDocumentTypes` `public.item` required; CLI must stay unsandboxed. | Alternative only if edit-in-place original URL drops are mandatory; see section 10.8. |
| CLI-owned APFS snapshot spool (`verification/spool-probe/`) | Copy-only contract (`NSDragOperation.copy`) matching current Poros drag behavior. Automated 2026-12-14 probe: CLI clones Desktop, Documents, Downloads under `DARWIN_USER_TEMP_DIR` via `fclonefileat` (median 0.108–0.113 ms) with 4,096 B physical delta on a 32 MiB APFS DMG; GUI holds zero TCC folder permissions, zero entitlements, zero bookmarks, and never opens original paths; ad-hoc signing works without App Groups; TOCTOU/xattr/lifecycle/ENOSPC/quota controls verified automatically. | Changes "no temp copies" contract (requires copy-only delivery, bounded cross-volume copy, logical quota, retention grace, and startup GC); regular local files only initially; same-UID socket manipulation remains possible without signed peer identity; detached unsandboxed CLI outside terminal TCC attribution triggered `AUTHREQ_PROMPTING` in `launchctl submit`; interactive native drag-out hashes remain manual (Appendix B). | Leading candidate for copy-only Poros delivery pending Appendix B native drag hashes and maintainer approval (section 10). |
| Sandboxed GUI + explicit `NSOpenPanel`/user selection only | Strong explicit user intent; no programmatic path authority; no broad grants. | Breaks low-friction terminal-first flow for every add; no prototype/manual verification yet; still needs signed IPC and endpoint discovery. | Fallback for protected/denied paths or if automation is unacceptable; decide UX. |
| Signed authenticated IPC (LOCAL_PEERTOKEN/audit-token SecRequirement, or XPC peer requirement) | Public APIs exist; protects path disclosure/mutation/impersonation against same-account processes if peer must satisfy team/identifier requirement; does not itself change filesystem authority. | Requires Apple Development/Developer ID identity and team-anchored requirement; ad-hoc cannot satisfy stable identity; must protect both directions and never downgrade to UID-only; XPC adds launchd/plist or endpoint lifecycle work. | Recommended requirement if shelf confidentiality/integrity matters; validate minimal signed test before protocol adoption. |
| General clipboard baseline | Existing upstream baseline, not required by CLI. | Privacy leakage, silent failures on protected files, violates no clipboard polling requirement. | Rejected. |
| Full Disk Access / broad sandbox file entitlements | Would give content access broadly. | Unnecessary broad grant; task forbids FDA workaround; release gate concerns. | Rejected. |

## 5. Recommended security and authority model

1. **Fail closed now.** Keep production claims off. Collect the missing
   interactive recipient evidence and signing evidence before changing the
   production protocol. Do not send security-scoped bookmarks over the
   UID-only socket and do not add persistent capabilities.
2. **Preferred target (when a signing identity and provisioned App Group are
   available):**
   - GUI app is sandboxed with `com.apple.security.app-sandbox` and
     `com.apple.security.files.user-selected.read-only`; no read-write, no
     broad folder entitlements, no FDA.
   - GUI never treats a path received over socket as sufficient authority.
     Authority comes only from an OS-mediated URL grant (document-open/open
     panel) or a validated security-scoped bookmark held in memory while the
     shelf entry exists.
   - Keep the CLI unsandboxed and use a signed peer identity check, anchored to
     the team/identifier, for both directions (or XPC with
     `xpc_connection_set_peer_code_signing_requirement`). Do not downgrade to
     UID-only when a signed requirement is available.
   - Hold scoped access only while needed; validate identity and availability
     before drag; release on remove, clear, eviction, quit, and drag end.
     Reject any item that no longer matches its recorded identity. Prefer
     rejecting directories in authority-safe mode unless maintainer explicitly
     accepts descendant access and the UI discloses it.
   - For terminal-first staging, the CLI would need a verified handoff
     (likely Launch Services document-open of the same paths, or an explicit
     GUI selection for protected/denied cases). The 2026-12-14 sandboxed
     probe proved document-open content reads work for protected Desktop,
     Documents, and Downloads files without FDA, using exact bundle selection
     and focus preservation. It also showed the sender is not authenticated
     (any same-account process can inject a document-open grant for a path),
     sender completion is not admission acknowledgment, cancellation replies
     are not propagated, implicit grants survive regular-file replacement and
     are not revoked by `stopAccessing`, and events can regroup/reorder/resolve
     symlinks. Production must treat document-open as an unauthenticated OS
     grant, not as proof of CLI intent; maintainer must approve how the GUI
     confirms user intent, acknowledges admission, and limits authority. Keep
     the CLI unsandboxed. Use explicit `NSOpenPanel` selection for protected or
     denied paths if automated document-open trust is rejected.
3. **Fallback if sandbox handoff is rejected or cannot be made reliable:**
   - Keep the unsandboxed GUI and path-only socket, but only after explicit
     maintainer approval of disclosed limitations: same-account clients can
     read/change/probe the shelf; GUI inherits user TCC/folder authority and
     can be a confused deputy; no same-user confidentiality. Complete the
     manual recipient/FDA-off/TCC matrix first. If code identity is required,
     require a stable signed identity and verify peers; ad-hoc remains
     local-only.
4. **Supported scope:** start with ordinary local user files and explicitly
   selected files; require manual verification for Desktop, Documents,
   Downloads, directories, symlinks, and multi-file selections. Reject
   unsupported/nonlocal/special items. Prefer explicit failure over silent
   disclosure.
5. **No persistence, no copy:** do not write bookmarks or staged files to
   disk for the prototype; do not copy/transform source files; no background
   polling or clipboard access.

## 6. Supported filesystem and permission matrix

Status key: O = observed in this research run; O-? = observed mechanism only,
not end-to-end native drag; U = unverified.

| Path type / condition | Current unsandboxed prototype | Sandbox direct path | Launch Services document-open | Bookmark / scope | Native drag recipient |
| --- | --- | --- | --- | --- | --- |
| Ordinary local file under `/private/tmp` | O: metadata admission and read-safe path checks; raw socket exposure observed. | O-? direct exec read denied `EPERM`; metadata `lstat` visible. | O: exact bytes/SHA-256 read granted (sandbox-only and read-only entitlement). | O-?: resolve grants read; stop revokes; rename keeps inode/stale path; replace/delete loses original. | Maintainer report O-?: native transfer succeeded; filenames/hashes/FDA-off not independently captured (U). |
| Non-ASCII filename (`two-文.txt`) | O: listed/admitted in probe setup; CLI path rules reviewed. | U direct; not separately extracted. | O: multi-item delivery and hash verified. | U separately. | U. |
| Directory | O: accepted by CLI admission. | O-? direct path requires scope; metadata visible. | O: listing and child content readable under grant. | O-?: directory bookmark saved, child read via open; bookmark-resolved directory read U. | U; descendant disclosure untested. |
| Symlink | O: `realpath` resolves to target and list displays target path. | O-? direct read denied without scope. | O: delivered as resolved target path; delayed swap to unapproved symlink denied `EPERM`. | U for symlink-specific bookmark. | U. |
| Mode-000 / POSIX denied | O: CLI exit 4; raw socket error 4; batch fails before mutation. | O-?: metadata visible; read `EPERM` when scoped or unscoped. | O: URL delivered, `startAccessingSecurityScopedResource() == true`, read fails `EACCES` (13). | O-?: bookmark creation fails. | U; must reject/handle visibly. |
| Missing path / symlink target | O: CLI exit 3; raw socket error 3. | U direct (no content). | U. | U. | U. |
| Replacement / delete while staged | O-?: current item matches device/inode/birth and revalidates; no race promise. | O-?: atomic regular-file replacement read under document-open grant; symlink swap denied. | O: path-based replacement read new bytes; symlink target denied. | O-?: rename stale path keeps original; replacement/delete resolution fails. | U; must verify at drag and report failure. |
| Desktop / Documents / Downloads | Maintainer report O-?: admitted without prompts under cmux Files/Folders with FDA off, then native drag failed; TCC-restricted helper showed `access=0` while `open=EPERM`; raw GUI content read U. | O: launch-only path access denied `access=-1`, open `EPERM`, read `Code257`; metadata/lstat visible. | O: cold/warm document-open read exact hashes for all three without FDA; protected directory child matched; sender can be unprivileged (no sender auth). | O-?: scoped bookmarks saved 796/804/804 bytes and resolved in fresh process; afterStop revoked; persistent storage prohibited. | U: manual probe drag hashes pending; production path-only drag failed maintainer-reported. |
| External / removable / network volume | Rejected in code for nonlocal `MNT_LOCAL`; not rerun with native drag. | U. | U. | U. | U. |
| Special files (sockets/FIFOs/devices) and unsupported types | Rejected by implementation (`S_IFREG`/`S_IFDIR` only); metadata tests in prior evidence. | U. | U. | U. | U. |
| Hard links / multiple links | Code tracks path plus device/inode/birth and preserves names; no dedicated experiment here. | U. | U. | U. | U. |
| Same-account local client | O: can list, probe, clear, and impersonate via socket/fake bundle. | Container socket connect from host observed; need peer identity check. | N/A for socket trust. | Do not transfer bookmark on UID-only endpoint. | N/A. |
| Other-account client | Code checks peer UID; runtime test U. | U. | U. | U. | N/A. |

For implementation admission, keep rejecting missing/denied/nonlocal/special
paths atomically before mutation. Treat directory acceptance and multi-file
document-open batches as explicit maintainer decisions because directory
grants include descendants and Launch Services event grouping is not atomic.

## 7. Explicit limitations and rejected alternatives

- **No FDA:** not requested, not granted, not bypassed. The 2026-12-14
  sandboxed probe proves document-open content reads for protected Desktop,
  Documents and Downloads without FDA, but the current unsandboxed path-only
  GUI still fails maintainer-reported protected drag; protected paths remain
  unsupported in production until a chosen authority model and native
  recipient hashes pass.
- **No unauthenticated document-open trust:** Launch Services document-open
  grants receiver content access from an arbitrary same-account URL sender.
  It is not sender authentication, has no sender-visible admission/cancel
  acknowledgment, follows regular-file path replacement, and implicit grants
  are not revoked by `stopAccessing`. Do not treat it as a trusted mutation
  channel without a maintainer-approved user-intent check.
- **No manual Files and Folders dependency as architecture:** asking users to
  add an app in Privacy settings is not CLI-first, cannot be programmatically
  requested, and did not fix the maintainer-reported unsandboxed drag case
  (Poros had no privacy entry). Do not require it as a hidden prerequisite.
- **No security-scoped bookmark transfer by default:** bookmarks are
  capabilities. Sending them over the current UID-only socket would violate
  the requirement to authenticate the receiver before transferring sensitive
  payloads; no production bookmark channel is recommended. In-memory scope
  retention is only a candidate for a future signed prototype.
- **No persistent capabilities or shelf files:** keep no bookmark files or
  source copies in the product. The probe saved bookmarks only to measure
  lifetime; that is experimental output inside the probe container.
- **No ad-hoc identity claim:** an ad-hoc bundle can share bundle id/path and
  cannot support a team-anchored requirement; observed fake server accepted by
  CLI. Do not describe bundle checks as signer authentication.
- **No broad entitlements:** reject read-write file access, all-files access,
  Downloads folder entitlement, and FDA as unnecessary for the purpose.
- **No clipboard baseline:** general pasteboard polling is rejected for
  privacy and silent failure behavior; no polling is required by the CLI
  model.
- **No temp copies or previews:** changing names/bytes/identity to work around
  TCC or sandbox is rejected; it breaks source fidelity and can bypass user
  expectations.
- **No automatic release or hidden multi-file disclosure:** dragging remains
  user-initiated; snapshot the offered set and fail visibly for missing,
  inaccessible, or replaced items. Inspect expanded selection before drag.
- **No XPC on ad-hoc identity as a security fix:** XPC peer requirements only
  help with a stable signed requirement; adding XPC alone would add moving
  parts without solving the identity gap. A signed configuration must be
  tested before choosing XPC over the socket.
- **No claim of race-free handoff:** path-based grants and recorder checks
  have TOCTOU limits; document them and validate before drag.

## 8. Narrowly scoped implementation plan

This research does not authorize a production rewrite. The smallest next
steps are:

1. **Completed in this change:** add this decision record and the reproducible
   probe fixtures under `verification/authority-probe/`; preserve existing
   behavior and MIT license. Update `verification/README.md` only to point to
   this record. The protected-file follow-up added `access-check` and
   document-open/drag-panel probe modes and recorded automated evidence.
2. **Immediate manual experiment:** run Appendix A step 9 with the sandboxed
   probe, drag delivered protected Desktop/Documents/Downloads fixtures into
   `verification/receiver.html`, and record receiver filename/byte count/SHA-256
   against the source hashes. Do not claim native transfer until hashes match.
3. **Maintainer gate:** decide same-account threat acceptance, signing model,
   document-open sender-injection/acknowledgment policy, sandbox vs unsandboxed
   fallback, directory policy, and protected-folder policy (section 9). Do not
   change protocol before these decisions.
4. **If signed sandbox prototype is approved:** on a host with an Apple
   Development (or approved Developer ID) identity and provisioned App Group,
   make the smallest probe change to verify:
   - App Group container creation/discovery between unsandboxed CLI and
     sandboxed GUI, path length under `sun_path`, ownership/mode checks;
   - authenticated peer verification (audit token + signing requirement, or
     XPC requirement) with a wrong-identity/replaced-binary negative test;
   - document-open handoff from the unsandboxed CLI, batch/grouping behavior,
     symlink resolution, user-intent confirmation, explicit admission ack, and
     matching to the initiating request token without ordering assumptions;
   - scope start/stop and release on remove/clear/eviction/quit; reject
     replaced identities and unauthorized document-open events; decide
     directory handling.
   Keep paths-only/no bookmark transfer if any auth gap remains. Stop and
   report if binding/identity or handoff cannot be proven.
5. **If unsandboxed no-FDA fallback is approved:** keep the current socket
   shape initially, document its limits, and add either signed peer
   verification or an explicit maintainer-recorded acceptance of UID-only
   risk. Do not add clipboard/FDA/persistence.
6. **Acceptance evidence before release:** run the manual native checklist
   below with both terminal host and Poros FDA off, capture receiver-reported
   original filenames, byte counts, and SHA-256 hashes for both drag surfaces,
   and record failures/unverified cases in the decision record or a follow-up
   verification report. Only then update production protocol/docs.

## 9. Remaining decisions requiring maintainer approval

| Decision | Options | Recommendation |
| --- | --- | --- |
| Same-account threat model | Accept UID-only local socket with disclosed limits vs require signed peer identity | Private `0700`/`0600` permissions do not authenticate same-UID callers; require signed peer identity for production trust or explicitly approve UID-only local risk. |
| Signing / distribution identity | Ad-hoc source build vs Apple Development local identity vs Developer ID + notarization | Ad-hoc cannot authenticate; approve a signed test configuration first. Public binary distribution is separately unauthorized. |
| Production filesystem architecture | CLI-owned APFS snapshot spool (copy-only) vs sandboxed GUI document-open (original URL) vs unsandboxed no-FDA fallback | Prefer CLI-owned APFS snapshot spool for copy-only delivery (zero GUI TCC/entitlements/App Group/paid signing, `fclonefileat` CoW); choose sandboxed document-open only if edit-in-place original URLs are mandatory and its grant/signing costs are accepted. |
| Snapshot vs no-copy contract | Copy-only staged snapshots (`fclonefileat` + bounded descriptor copy) vs original-file references | Approve explicit copy-only snapshot contract (section 10.6), logical-byte quota, and post-drop retention policy before production migration. |
| Document-open sender trust and admission ack | Accept any same-account document-open event as OS grant vs require user-intent confirmation/authenticated trigger and explicit app-level admission ack | Do not treat Launch Services sender or completion as authenticated/acknowledged; approve a user-intent and acknowledgment policy before production. |
| Sandbox endpoint sharing | Provisioned App Group container vs another documented path/discovery scheme | Only approve an actually provisioned signed App Group; ad-hoc group write failed here. |
| CLI sandbox status | Keep terminal CLI unsandboxed vs sandboxed helper | Keep unsandboxed for now; sandboxed sender could not launch the receiver via Launch Services. |
| Directory entries | Reject directories in authority-safe mode vs allow with descendant warning | Reject by default in sandboxed authority mode unless explicitly approved; directory grant covers all descendants. |
| Protected folders (Desktop/Documents/Downloads) | Support via user consent/open panel vs mark unsupported | Automated sandboxed document-open probe read all three without FDA with exact hashes; maintainer-reported unsandboxed production drag still failed. Run Appendix A step 9 native drag hash check before claiming support. |
| Multi-file / batch semantics | Keep atomic CLI batch via socket vs accept Launch Services event grouping | Do not depend on LS event grouping/order; keep batch validation protocol or require explicit selection. |
| Bookmark persistence | In-memory only vs on-disk persistent capabilities | Obsolete under CLI-owned spool (no bookmarks); keep in-memory/session-only if document-open is chosen instead. |
| Platform/volume support | macOS 13/27.2, external/removable/network volumes | Verify macOS 13/27.2 separately; keep `MNT_LOCAL` requirement and bounded cross-volume copy policy (`128 MiB` default cap in probe). |

## Appendix A: Interactive native verification checklist (human required)

Do not use confidential files. Use disposable fixtures. Never send Mail or
Teams drafts; verify attachment names and discard drafts. `receiver.html`
computes SHA-256 locally and does not upload files.

1. Prepare fixtures and record hashes:

```sh
M=/private/tmp/poros-manual-fixtures
rm -rf "$M"; mkdir -p "$M/folder"
printf 'ordinary fixture\n' > "$M/ordinary.txt"
printf 'multi one\n' > "$M/multi-one.txt"
printf 'multi two\n' > "$M/multi-two.txt"
printf 'child\n' > "$M/folder/child.txt"
ln -s "$M/ordinary.txt" "$M/link.txt"
printf 'denied\n' > "$M/denied.txt"; chmod 000 "$M/denied.txt"
shasum -a 256 "$M/ordinary.txt" "$M/multi-one.txt" "$M/multi-two.txt" "$M/folder/child.txt"
stat -f '%N %z bytes' "$M/ordinary.txt" "$M/multi-one.txt" "$M/multi-two.txt"
```

For Desktop, Documents, and Downloads, create a separate disposable file in
each folder and record its `shasum -a 256` output; do not use existing user
files.

2. Turn FDA off manually for both the terminal host app (for example cmux or
   Terminal) and Poros in System Settings > Privacy & Security > Full Disk
   Access, then quit and reopen the terminal and kill old Poros GUI:
   `pkill -x PorosGUI`. Confirm in the UI that neither toggle is on. (This
   research did not confirm TCC state through the database.)

3. Build and start the receiver in a browser:

```sh
cd /Users/curedbylethe/Documents/Programming/poros
pkill -x PorosGUI 2>/dev/null || true
swift build && swift test && ./build.sh
open "file://$PWD/verification/receiver.html"
```

Use a browser that shows the receiver page. Keep it visible.

4. Stage and test the mini surface (all entries offered):

```sh
./build/poros add -- "$M/ordinary.txt" "$M/multi-one.txt" "$M/multi-two.txt"
```

The CLI exits; the GUI stays running. Drag from the mini panel into the
receiver. Record receiver filename, byte count, SHA-256; compare with fixture
hash. Test cancel with Esc, then drag again. Test the receiver's optional 10 s
delay and drag while waiting.

5. Test the expanded surface and selection:

```sh
./build/poros show
```

Drag one selected row, then multiple selected rows, then drag the directory
and symlink separately. Record whether the symlink arrives as resolved name
and whether directory contents appear. Use `./build/poros list --json` and
`./build/poros remove <id>` to stage/remove specific entries. Verify removed
entries cannot be dragged and that replacement/removal of a staged file before
drag fails visibly or matches the observed behavior; never infer success from
metadata.

6. Test denied/protected paths:

```sh
./build/poros add -- "$M/denied.txt"; echo "denied exit=$?"
./build/poros add -- "$M/ordinary.txt"
```

Drag ordinary files into Finder to a new disposable folder and compare
`shasum -a 256`. Add each disposable Desktop/Documents/Downloads file with
`./build/poros add -- "$PATH"`; record whether admission succeeds, whether a
system permission prompt appears, and whether receiver hashes match. Do not
grant FDA to make a test pass; record denial or prompt as observed behavior.
For a protected file that cannot be read, mark it unsupported until a future
authority model proves explicit selection.

7. Optional destination drafts: drag into a Mail/Teams draft and verify the
attached filename/bytes, then discard without sending; repeat in a browser
upload field without submitting. Record observed filenames and failures.

8. Capture final state:

```sh
./build/poros list --json
./build/poros status
./build/poros clear
./build/poros hide
```

Record the surface, fixture, destination, original name, byte count, SHA-256,
FDA-off confirmation, and pass/fail/unverified result. If any hash differs,
a drop silently fails, or protected-folder behavior is unclear, stop before
choosing a production architecture.

9. Sandboxed document-open drag probe (experimental, manual):

Keep FDA disabled and use only disposable protected fixtures (recreate the
fixtures from the created-files block in section 3 if they were removed). Start
with the receiver page from step 3 open in the browser. Build and launch the
sandboxed probe panel, then deliver the protected fixtures by Launch Services:

```sh
cd /Users/curedbylethe/Documents/Programming/poros
./verification/authority-probe/build-probe.sh \
  /private/tmp/poros-authority-probe/build-sandbox \
  ./verification/authority-probe/entitlements-readonly.plist
pkill -x AuthorityProbe 2>/dev/null || true
P=/private/tmp/poros-authority-probe/build-sandbox
"$P/launcher" launch "$P/Probe.app" --drag --reply success --watch
"$P/launcher" send "$P/Probe.app" \
  "$HOME/Desktop/poros-probe-desktop.txt" \
  "$HOME/Documents/poros-probe-documents.txt" \
  "$HOME/Downloads/poros-probe-downloads.txt"
```

The probe panel shows one row per delivered URL. Drag each row into the
browser receiver. The receiver must show the original filename, byte count and
SHA-256 matching the source hashes above (desktop `72d7af...`, documents
`d481ba...`, downloads `8879ec...`). Check the probe log for `event=open`,
`drag_start`, `drag_end`, and `active=false`:

```sh
sed -n '1,200p' "$HOME/Library/Containers/org.poros.AuthorityProbe/Data/probe.log"
```

Also try cancelling a drag with Esc, dragging after the receiver's 10 s delay,
and quitting the probe then verifying that a fresh path-only launch cannot read
the protected file. Record name/bytes/SHA-256 or exact failure; do not count
CLI/sender success or previews as transfer. Cleanup: `pkill -x AuthorityProbe`
(quit old probe processes). If receiver hashes do not match, mark the
document-open approach unsuccessful for native drag and fall back to explicit
read-only selection as an unverified alternative rather than claiming success.

---

## 10. CLI-owned APFS snapshot staging feasibility (2026-12-14)

Status: automated feasibility and lifecycle evaluation completed under
`verification/spool-probe/`; production sources untouched; interactive native
drag-and-drop receipt pending human execution (Appendix B).

### 10.1 Prototype architecture (`verification/spool-probe/`)

The isolated prototype replaces original-file path passing with CLI-owned
copy-on-write snapshot staging and strict GUI-side object isolation:

- **Files:** `Info.plist` (`org.poros.SpoolProbe`, `LSUIElement=true`, no
  `CFBundleDocumentTypes`, no privacy usage descriptions, no sandbox or App
  Group entitlements), `SpoolCommon.swift`, `SpoolCLI.swift`, `SpoolGUI.swift`,
  `build-probe.sh`, and `run-experiments.py`.
- **Ad-hoc signature (`codesign -dv` / `codesign -d --entitlements -`):**
  `Identifier=org.poros.SpoolProbe`, `Signature=adhoc`, `TeamIdentifier=not set`,
  zero entitlements.
- **Spool directory layout under `confstr(_CS_DARWIN_USER_TEMP_DIR)`**
  (`/var/folders/13/j7tlf4xn5r1c6nhw_xy7mk6w0000gn/T/poros-spool-probe` on the
  test host, overridable via `POROS_SPOOL_PROBE_ROOT` for isolated DMG tests):
  - `ipc` (`0600` Unix stream socket), `ipc.lock` (`0600`), `ipc.launch` (`0600`).
  - `spool/` (`0700`):
    - `spool/staging/<batch-uuid>/` (`0700`, CLI-owned during staging, locked
      with `.lock` via `flock(LOCK_EX)` until CLI finishes) containing
      `<object-uuid>/<original-filename>`.
    - `spool/objects/<object-uuid>/<original-filename>` (GUI-owned after
      atomic `renameat` during `add` admission).
- **Wire protocol without original paths:** `StagedRef` carries only
  `{objectId: UUID, filename: String, size: UInt64, method: "clone"|"copy"}`
  plus `batchId: UUID`. The GUI never receives, resolves, or opens any
  caller-supplied original filesystem path.
- **CLI staging pipeline (`SpoolCLI.swift`):**
  1. Validates CLI arguments and opens each source **before** creating spool
     directories or contacting IPC using `open(absPath, O_RDONLY | O_NONBLOCK | O_CLOEXEC)`.
  2. Validates `fstat` (`S_IFREG` regular files only), `fstatfs` (`MNT_LOCAL`
     local volumes only), filename syntax (non-empty, `<= 255` UTF-8 bytes, no
     `/`, no `\0`, not `.` or `..`), batch deduplication by `(st_dev, st_ino)`,
     max 20 distinct objects per batch, and total batch size within quota.
  3. Creates `spool/staging/<batch-uuid>/<object-uuid>` (`0700`) and stages
     from the already-open `srcFD` using:
     `fclonefileat(srcFD, objDirFD, filename, CLONE_NOFOLLOW | CLONE_NOOWNERCOPY | CLONE_NOFOLLOW_ANY | CLONE_RESOLVE_BENEATH)`
     (`0x0001 | 0x0002 | 0x0008 | 0x0010`), intentionally **omitting** `CLONE_ACL`.
  4. Falls back to bounded `pread`/`write` descriptor copying (256 KiB buffer,
     default 128 MiB cap) **only** on `EXDEV`, `ENOTSUP`, or `EOPNOTSUPP` (never on
     `EACCES`, `EPERM`, `ENOSPC`, or `EDQUOT`), preserving `com.apple.quarantine`
     via `fgetxattr`/`fsetxattr` and unlinking partial targets on any failure.
  5. Hardens the staged file via `openat(objDirFD, filename, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)`:
     `fstat` check (`S_IFREG`, `st_uid == geteuid()`, `st_nlink == 1`),
     `fchflags(dstFD, 0)` to clear `UF_IMMUTABLE`/`UF_APPEND`, temporary
     `fchmod(dstFD, 0o600)` so `fremovexattr` succeeds on read-only sources,
     stripping all xattrs except `com.apple.quarantine`, and final `fchmod(dstFD, 0o400)`.
  6. Closes all source descriptors (`srcFD`) before sending the `add` IPC request
     and exiting.
- **GUI verification & drag source (`SpoolGUI.swift`):**
  - Verifies every staged object off-hierarchy via `openat(..., O_NOFOLLOW)`,
    `fdopendir` strict child check (only `[".", "..", filename]`), and `fstat`
    (`S_IFREG`, `st_uid == geteuid()`, `st_nlink == 1`, mode `0o400`, same
    `st_dev` as spool root, exact expected `st_size`, and 1-byte `pread` if
    non-empty).
  - Nonactivating floating `NSPanel` (`.nonactivatingPanel`, `.floating`,
    `.canJoinAllSpaces`, `.fullScreenAuxiliary`, `.canJoinAllApplications`)
    offers staged URLs via `NSDraggingItem(pasteboardWriter: stagedURL as NSURL)`
    with `.copy` operation mask only.

### 10.2 Actual experimental results

All automated checks below were executed on macOS 27.0.1 (26A434), `arm64`,
Apple Swift 6.4.2, by `verification/spool-probe/run-experiments.py` using
disposable generated fixtures and disposable DMGs (raw JSON output recorded
during the run; no extrapolation).

#### Automated protected-folder staging (FDA off, zero GUI folder grants)

With `SpoolProbe.app` unsigned beyond ad-hoc and holding zero TCC folder entries:

| Fixture | Source bytes | Method | Staged mode / nlink | SHA-256 (source == staged) |
| --- | ---: | --- | --- | --- |
| `~/Desktop/poros-spool-probe-desktop.txt` | 48 | `clone` | `0o400` / `1` | `4c63e3f75126c71caf1b1373485d21f0cd90041faddd4b721d23d26fff154de4` |
| `~/Documents/poros-spool-probe-documents.txt` | 50 | `clone` | `0o400` / `1` | `fe55dbd6aaa135eebf3c9502604f6760463320d5e827d6bc420fe0e3a280cabb` |
| `~/Downloads/poros-spool-probe-downloads.txt` | 50 | `clone` | `0o400` / `1` | `4b1b5584f15ceca5d81d2ef62fa9df2f044fc12d54a273787d5d8956289b53dc` |

`gui.log` confirmed `SpoolProbeGUI` cold-launched without activating
(`active=false`, `frontmost` unchanged) and admitted all 3 objects under
`$TMPDIR/poros-spool-probe/spool/objects/<UUID>/<filename>` without accessing
any original path.

#### Security experiments (automated)

| Experiment | Observed result |
| --- | --- |
| Unprivileged caller (`SandboxedCLI.app` signed with `entitlements-sandbox.plist`) adding `~/Desktop/poros-spool-probe-desktop.txt` | Denied in `open()` with exit `4` (`Cannot access path.`), zero TCC prompt; GUI shelf count `0`, `physicalObjectDirs=0`. |
| Unprivileged detached caller (`launchctl submit` invoking unsandboxed `spool-cli` on Desktop) | **Observed TCC finding:** `/bin/cat` failed immediately (`Operation not permitted`, `rc=1`), whereas unsandboxed ad-hoc `spool-cli` triggered `tccd` `AUTHREQ_PROMPTING` (`kTCCServiceSystemPolicyDesktopFolder`), blocking `open()` pending user prompt (section 10.3). |
| IPC injection (`objectId` as `/etc/passwd` or Desktop path; `filename` as Desktop path, `../secret`, `a/b`, `.`, `..`, `""`, `\0`, 256-byte name) | All 10 cases rejected with error `7` (`rejected`); shelf unchanged. |
| Spool boundary escapes in `staging/` (`symlink_file`, `symlink_object_dir`, `hardlink_nlink2`, `bad_mode_0644`, `directory_not_file`, `fifo_special_file`, `extra_sibling_file`) | All 7 cases rejected with error `7` (`rejected`). Initial FIFO test timed out before adding `O_NONBLOCK` to `open`/`openat`; adding `O_NONBLOCK` caused immediate `fstat` rejection. |
| Source replacement TOCTOU (`SPOOL_PROBE_DELAY_AFTER_OPEN_MS=400` between `open`/`fstat` and `fclonefileat`) | Both atomic `os.replace` (`v2`) and symlink swap at 100 ms produced staged SHA-256 matching `v1` (`3e0b9e0c...`). |
| Staged independence after source hard-link write, in-place overwrite, atomic replace, and `unlink` | Staged file retained original SHA-256 (`2e0e9977...`) and `st_nlink == 1`. |
| Attribute/xattr/ACL/flag hardening (`0o755` source with `com.apple.quarantine`, `com.poros.custom`, ACL `everyone allow read`, `chflags uchg`) | Both `clone` and `copy` paths produced mode `0o400`, `flags=0`, no ACL (`+` absent), `com.apple.quarantine` preserved, `com.poros.custom` stripped, and clean `unlink` on `remove`/`gc`. Kernel-managed `com.apple.provenance` remained present (not removable by user-space `fremovexattr`). |
| Same-account raw socket client (no CLI binary) | Raw Python client under same UID read shelf (`raw_list_count=1`) and cleared shelf (`raw_clear_count=0`), confirming `0700`/`0600` permissions do not authenticate same-UID callers. |

#### Lifecycle experiments (automated)

| Experiment | Observed result |
| --- | --- |
| Atomic batch rollback (missing path, mode-000 path, directory mixed with valid file) | Exits `3`, `4`, `7` respectively; GUI shelf count `0`, `physicalObjectDirs=0`. |
| 4x concurrent cold-start `spool-cli add` | All 4 returned exit `0`; single GUI admitted `count=4`, `staging_leftovers=0`. |
| Lost acknowledgment (`SPOOL_PROBE_DROP_REPLY=1`) | CLI exited `8` (`unknown`); GUI retained `count=1`, `physicalObjectDirs=1` (CLI did not delete committed object). |
| Logical removal vs physical deletion (`SPOOL_PROBE_RETENTION_MS=1200`) | After `remove`: `count=0`, `retiredCount=1`, staged file remained readable during grace, deleted after grace (`physicalObjectDirs=0`). Same verified for 21-item eviction (`active=20`, `retired=1`, readable during grace, deleted after grace). |
| Active drag pinning (`debug-drag-start` -> `clear` -> wait 1.4s -> `debug-drag-end` -> wait 1.4s) | Object remained physically on disk across `clear` + grace while `activeDrags > 0`, remained across post-drag grace immediately after `debug-drag-end`, and was physically deleted after post-drag grace elapsed. |
| CLI crash (`SPOOL_PROBE_CRASH_AFTER_STAGE=1`, exit `99`) | Left `1` unlocked dir in `staging/`; `gc` swept it to `0`. |
| GUI `SIGKILL` + startup recovery with sibling file `keep-me.txt` in `<root>` | `1` dir in `objects/` after `SIGKILL`; GUI restart swept `objects/` to `0` while preserving `keep-me.txt` intact. |
| Logical-byte quota (`SPOOL_PROBE_MAX_BYTES=1048576` with 600 KiB file) | 2nd `add` rejected exit `7` while 1st active (`600 KiB`) and after `clear` while retired (`600 KiB`); succeeded exit `0` after retention grace expired. |
| Disk exhaustion (`ENOSPC` on 4 MiB HFS+ DMG with ~300 KiB free, 1 MiB cross-volume copy) | CLI exited `7`, `count=0`, `physicalObjectDirs=0`, `staging_leftovers=0` (partial file unlinked cleanly). |

#### Interactive native verification status

**Not yet executed.** Automated tests verified staged file bytes, SHA-256,
nonactivating panel admission, and drag-session lifecycle hooks (`debugDragStart`/
`debugDragEnd`). Interactive drag-and-drop from `SpoolProbe.app` into
`verification/receiver.html` (including 10 s delayed read and `Esc` cancel),
Safari, Finder, and Mail drafts remains manual per Appendix B.

### 10.3 Filesystem and security limitations

- **Same-account UID trust boundary is unchanged:** Owner-only `0700`/`0600`
  spool and socket permissions isolate **other** macOS user accounts only; they
  do **not** authenticate processes running under the same UID. Any same-account
  process can still connect to the socket (`list`, `clear`, `remove`), stage
  arbitrary readable files into `staging/`, or impersonate an ad-hoc server.
  Strong same-account peer verification still requires a stable team-anchored
  signing identity (not available under ad-hoc signing).
- **Detached-CLI TCC prompt risk:** When invoked inside a user terminal
  (e.g., cmux/Terminal/Yazi), `spool-cli` inherits the terminal's TCC
  responsible-process attribution and reads Desktop/Documents/Downloads with
  zero new prompts. When an unsandboxed ad-hoc `spool-cli` runs outside
  terminal attribution (observed under `launchctl submit`), macOS TCC treats
  `spool-cli` itself as the responsible process and blocks `open()` on
  `AUTHREQ_PROMPTING` (`kTCCServiceSystemPolicyDesktopFolder`), whose `cdhash`
  breaks on every ad-hoc rebuild.
- **Attribute, xattr, ACL, and BSD flag policy:**
  - `com.apple.quarantine` **is preserved** on both `fclonefileat` and
    descriptor copy so downloaded files never lose Gatekeeper quarantine.
  - `com.apple.provenance` is kernel-managed on macOS 13+ and remains on staged
    files (`fremovexattr` does not remove it).
  - Non-security custom xattrs and ACLs (`CLONE_ACL` omitted) are stripped;
    BSD flags are cleared with `fchflags(dstFD, 0)` so source `uchg`/`uappnd`
    flags cannot prevent spool cleanup; final mode is `0o400`.
- **Supported file types and FIFO blocking:** Prototype accepts local
  (`MNT_LOCAL`) regular files (`S_IFREG`) only. Directories, symlinks-as-symlinks,
  special files, and remote volumes are rejected; `O_NONBLOCK` is mandatory on
  `open`/`openat` so malicious or accidental FIFOs fail `fstat` immediately
  instead of blocking the caller or GUI accept worker.
- **Copy-only contract:** Dropping a staged clone onto an editor opens the
  snapshot under `$TMPDIR`, not the original path; edits in the editor will not
  modify the original file.
- **Cross-volume / non-APFS limits:** `fclonefileat` only succeeds on the same
  clone-capable APFS volume; cross-volume (`EXDEV`, errno 18) and HFS+
  (`ENOTSUP`, errno 45) staging incurs real byte-copy latency, full disk
  allocation, and a strict byte cap (`128 MiB` in probe).

### 10.4 Measured performance

All timings and byte counts below were measured directly on the test host:

#### Single-file latency and cold start

| Workload | `fclonefileat` only (median / p95 ms) | CLI `stage-only` total (median / p95 ms) | Warm `add` E2E (median / p95 ms) |
| --- | --- | --- | --- |
| 4 KiB (`n=15`) | 0.113 / 0.168 | 1.433 / 1.898 | 10.916 / 14.998 |
| 1 MiB (`n=15`) | 0.108 / 0.195 | 1.419 / 3.264 | 9.765 / 15.802 |
| 10 MiB (`n=10`) | 0.109 / 0.123 | 1.338 / 1.629 | 9.860 / 11.188 |
| 100 MiB (`n=5`) | 0.109 / 0.149 | 1.352 / 1.622 | 10.807 / 12.143 |

Cold-start `add` (1 MiB, launching `SpoolProbe.app` via Launch Services, `n=3`):
min `262.176 ms`, median `263.185 ms`, p95/max `266.466 ms`.

#### Multi-file batch staging (1 MiB random files, `n=5` each)

| Batch size | CLI `stage-only` (median / p95 ms) | Warm `add` E2E (median / p95 ms) |
| --- | --- | --- |
| 1 file (1 MiB) | 1.397 / 4.070 | 10.089 / 12.563 |
| 5 files (5 MiB) | 2.409 / 2.493 | 12.553 / 13.397 |
| 10 files (10 MiB) | 3.601 / 3.723 | 16.032 / 16.817 |
| 20 files (20 MiB) | 6.453 / 6.694 | 23.776 / 24.131 |

#### Isolated 128 MiB APFS DMG physical storage (32 MiB random file)

| State | Volume used (`statvfs`) | Delta from prior step | `st_blocks * 512` |
| --- | ---: | ---: | ---: |
| Empty APFS volume baseline | 1,413,120 B | — | — |
| After 32 MiB source created | 34,959,360 B | +33,546,240 B | 33,554,432 B |
| After `fclonefileat` clone staged | 34,963,456 B | **+4,096 B** | 33,554,432 B |
| After overwriting 8 MiB of original in-place | 43,352,064 B | **+8,388,608 B** | — |
| After `clear` + `gc` deletes clone | 34,963,456 B | -8,388,608 B | — |

#### Cross-volume (`EXDEV`) and HFS+ (`ENOTSUP`) descriptor copy fallback

- Cross-volume APFS DMG -> main `$TMPDIR` (`EXDEV`, `errno=18`, 10 MiB, `n=5`):
  stage copy median `5.469 ms` (min `4.661`, max `28.548`), warm `add` E2E
  median `21.964 ms` (min `17.387`, max `184.154`). Same source rejected with
  exit `7` when `SPOOL_PROBE_MAX_COPY_BYTES=1048576`.
- HFS+ DMG local spool (`ENOTSUP`, `errno=45`, 10 MiB, `n=3`): stage copy median
  `2.107 ms` (min `1.831`, max `5.423`).

#### Memory usage

- `SpoolProbeGUI` RSS (`ps -o rss=`): `49,008 KiB` idle; `53,712 KiB` with 20
  staged 1 MiB entries.
- `spool-cli` peak RSS (`/usr/bin/time -l`): `8,536,064 B` (~8.14 MiB) for a
  100 MiB clone; `8,847,360 B` (~8.44 MiB) for a 10 MiB descriptor copy.

### 10.5 Recommended spool ownership and lifecycle

1. **Root & permissions:** `$TMPDIR/poros` (`0700`) containing `spool/staging/`
   (`0700`) and `spool/objects/` (`0700`). `DARWIN_USER_TEMP_DIR` is per-user,
   owner-only, and excluded from Time Machine / Spotlight indexing.
2. **Two-phase ownership handoff:**
   - **CLI owns `staging/<batch-uuid>/`** while opening, cloning/copying, and
     hardening objects, guarded by an exclusive `flock` on `.lock`. On any local
     failure or explicit GUI error reply, CLI deletes `staging/<batch-uuid>/`.
     On lost reply (exit `8`), CLI releases `.lock` and does **not** touch
     `objects/`.
   - **GUI owns `objects/<object-uuid>/`** after off-main validation and atomic
     `renameat` into `objects/`, rolling back all batch `renameat`s on error.
3. **Separate logical removal from physical deletion:**
   - `remove`, `clear`, and `>20` eviction immediately move items from `active`
     to `retired` (disappearing from `list` and the UI immediately) without
     unlinking the underlying file.
   - Dragging increments `activeDrags` on `beginDraggingSession` and decrements +
     stamps `lastDragEndedAt` on `draggingSession(_:endedAt:operation:)`.
   - Physical deletion (`unlinkat` inside verified `objects/<uuid>/`) runs only
     when `activeDrags == 0` **and** `now - max(retiredAt, lastDragEndedAt) >= retentionGrace`
     (e.g. `30 s` default, covering delayed receiver reads after drag completion).
4. **Bounded quota & crash recovery:**
   - Logical-byte quota (`activeBytes + retiredBytes <= maxTotalBytes`) bounds
     total CoW divergence and cross-volume copy exposure.
   - On startup (after acquiring `ipc.lock`) and periodically via timer, GUI
     sweeps unlocked dirs in `staging/` and orphaned dirs from crashed GUI
     sessions in `objects/`, strictly scoped inside `spool/staging/` and
     `spool/objects/` via `openat(..., O_NOFOLLOW)`.

### 10.6 Proposed snapshot semantics

- **Product contract:** Copy-only delivery (`NSDragOperation.copy` on both mini
  and full surfaces), matching Poros's existing drag operation mask.
- **Point-in-time snapshot:** Snapshot bytes come from the CLI's validated
  `srcFD` at `add` time (`O_RDONLY | O_NONBLOCK`). Subsequent edits, renames, or
  deletions of the original do not alter staged shelf entries.
- **Deduplication & re-add semantics:** Deduplicate repeated paths within a
  single `add` batch by `(st_dev, st_ino)`. Unlike reference-only `Shelf`, a
  new `add` of a previously staged path creates a **fresh snapshot** (because
  the original may have changed since the earlier stage); deduplicating by path
  across separate `add` calls would serve stale bytes silently.
- **Type scope:** Start with regular local (`MNT_LOCAL`) files (`S_IFREG`) only.
  Symlinks resolve to regular-file targets at `open()` time; hard links stage as
  independent `st_nlink == 1` snapshots. Directory snapshots (`fclonefileat` on
  directories or bounded archive/tree copy) remain deferred until explicit
  descendant/quota policy is approved.

### 10.7 Required production changes (plan only — not implemented)

1. **`Sources/PorosCore/Protocol.swift` / `Shelf.swift` (Protocol v3):**
   - Replace `Request.paths` on `add` with `batchId: UUID` and
     `objects: [StagedRef]` (`objectId`, `filename`, `size`, `method`); reject
     raw caller paths on the GUI listener.
   - Replace `ClipItem(path)` `access(R_OK)` admission with fd-verified
     `spool/objects/<uuid>/<filename>` validation (`O_NONBLOCK`, `O_NOFOLLOW`,
     `st_nlink == 1`, `0o400`, same `st_dev`) plus `retired` retention table,
     active-drag reference counting, logical-byte quota, and startup/GC sweeps.
2. **`Sources/poros/main.swift`:**
   - Move `open(O_RDONLY | O_NONBLOCK)` + `fstat` (`S_IFREG`) + `fstatfs`
     (`MNT_LOCAL`) + `fclonefileat` + bounded `EXDEV`/`ENOTSUP` descriptor copy
     + `fchflags`/`fchmod`/`xattr` hardening into the CLI before IPC `add`.
   - Enforce `close(srcFD)` before IPC/exit and cleanup rules on error vs exit `8`.
3. **`Sources/QuickDrop/main.swift`:**
   - Wire `MiniDragSource` and `ClipTableView.Coordinator` `NSDraggingSource`
     (`draggingSession(_:endedAt:operation:)`) to increment/decrement
     `activeDrags` on staged objects; show staged filename and copy-snapshot
     metadata cleanly.
4. **Docs & Yazi integration:**
   - Update `README.md`, `README_ja.md`, `verification/README.md`, and
     `examples/yazi/README.md` to document the copy-only snapshot contract,
     regular-file scope, copy size limit, retention grace, and same-account
     threat model.

### 10.8 Comparison: CLI-owned APFS spool vs sandboxed document-open

| Dimension | CLI-owned APFS snapshot spool | Sandboxed document-open + auth control |
| --- | --- | --- |
| Full Disk Access | Off (not needed) | Off (not needed) |
| GUI folder TCC / entitlements | **Zero** entitlements, zero TCC folder entries | Requires `app-sandbox` + `files.user-selected.read-only` + `CFBundleDocumentTypes` (`public.item`, pollutes Finder "Open With") |
| Confused-deputy protection | **CLI-enforced:** GUI never opens originals; sandboxed/unprivileged caller fails `open()` | **Weak:** any same-account process can inject OS grants via `NSWorkspace.open` |
| Signing & App Group dependency | Works with **ad-hoc** local builds; no App Group needed (signed peer auth still recommended for same-UID socket trust) | Requires provisioned signed App Group + team-anchored IPC auth to pair two-channel control cleanly |
| Admission ack & batch atomicity | **Single atomic IPC transaction** (`renameat` batch + exact ack/rollback) | **Unreliable:** LS regroups/reorders events, fires before launch completion, returns `error=nil` before GUI receipt |
| Grant lifetime & replacement races | Eliminated once `fclonefileat` completes; original mutations cannot leak into staged copy | Implicit OS grant follows same-path regular-file replacement and is not revoked by `stopAccessingSecurityScopedResource()` |
| Drop contract & compatibility | **Copy-only (`NSURL`)**; broad compatibility with browsers/Finder/Mail (verify in Appendix B) | **Original URL (`NSURL`)**; supports edit-in-place if receiver honors original path |
| Storage & lifecycle complexity | Needs staging/objects/retired lifecycle, retention grace, active-drag pinning, and bounded `EXDEV`/`ENOTSUP` copy cap | No file copies; still needs two-channel correlation and grant-state tracking |

---

## Appendix B: Interactive native verification for `spool-probe` (human required)

Run with Full Disk Access **off** for both terminal host and `SpoolProbe.app`,
using disposable fixtures only:

1. Build the probe and open the local Web Crypto receiver:

```sh
cd /Users/curedbylethe/Documents/Programming/poros
pkill -x SpoolProbeGUI 2>/dev/null || true
./verification/spool-probe/build-probe.sh /private/tmp/poros-spool-probe-build
open "file://$PWD/verification/receiver.html"
```

2. Create disposable protected fixtures and record source SHA-256 hashes:

```sh
printf 'poros-spool-desktop\n' > "$HOME/Desktop/poros-spool-desktop.txt"
printf 'poros-spool-documents\n' > "$HOME/Documents/poros-spool-documents.txt"
printf 'poros-spool-downloads\n' > "$HOME/Downloads/poros-spool-downloads.txt"
shasum -a 256 \
  "$HOME/Desktop/poros-spool-desktop.txt" \
  "$HOME/Documents/poros-spool-documents.txt" \
  "$HOME/Downloads/poros-spool-downloads.txt"
```

3. Stage via CLI without granting GUI folder permissions:

```sh
/private/tmp/poros-spool-probe-build/spool-cli add -- \
  "$HOME/Desktop/poros-spool-desktop.txt" \
  "$HOME/Documents/poros-spool-documents.txt" \
  "$HOME/Downloads/poros-spool-downloads.txt"
/private/tmp/poros-spool-probe-build/spool-cli list --json
```

4. Drag individual rows and **Drag All (3)** from the floating `Poros Spool Probe`
   panel into `receiver.html` (tested in Safari and another browser if
   available):
   - Compare each receiver-reported filename, byte length, and SHA-256 against
     step 2.
   - Enable the 10-second delay checkbox in `receiver.html`, start a drag, and
     immediately click `Clear` (or `spool-cli clear`) while the receiver waits;
     verify the delayed read succeeds within the 30-second retention window.
   - Start a drag, press `Esc` to cancel, and confirm no files are delivered.
5. Drag staged items into a Finder test folder and into a Mail draft (inspect
   attached filename/bytes, then discard draft without sending).
6. Inspect `$TMPDIR/poros-spool-probe/gui.log` for `active=false`,
   `drag_start`, `drag_end`, and `physical_delete`, then clean up:

```sh
/private/tmp/poros-spool-probe-build/spool-cli clear
pkill -x SpoolProbeGUI
rm -f "$HOME/Desktop/poros-spool-desktop.txt" \
  "$HOME/Documents/poros-spool-documents.txt" \
  "$HOME/Downloads/poros-spool-downloads.txt"
```

---

## 11. Production migration and verification (2026-12-14)

On 2026-12-14, the maintainer approved migrating production from original-path admission to Candidate E (CLI-owned APFS snapshot staging, Protocol v3), while explicitly deferring detailed Appendix B human native drag hash capture.

### 11.1 Production modules and protocol v3

- **`Sources/PorosCore/Spool.swift`:** `SpoolPolicy`, `SpoolLayout`, descriptor-relative directory/object verification (`openVerifiedDir`, `openVerifiedSubdir`, `verifyStagedObject`), depth- and device-bounded `removeChildDirSafely`, and `SpoolStager` (`openAndValidateSources` with `10 s` bounded open timeout, `fclonefileat` CoW cloning, `EXDEV`/`ENOTSUP`/`EOPNOTSUPP` `128 MiB` `descriptorCopy` fallback, `fchflags`/`fchmod`/xattr hardening).
- **`Sources/PorosCore/Protocol.swift` & `Socket.swift`:** Protocol `v == 3`. `Request.add` transmits `{batchId, objects: [StagedRef]}` (`objectId`, `filename`, `size`, `method`) with zero original paths. `Reply.items` returns `[ListedItem]` (`id`, `name`, `size`, `method`) with zero temporary spool paths. Incompatible v2/v3 peers fail closed with exit `6` (`Failure.incompatible`) without restarting the running app.
- **`Sources/PorosCore/Shelf.swift`:** Explicit `staged` -> `active` -> `retired` -> physical deletion lifecycle; off-main batch validation (`validateBatchOffMain`); atomic `renameat` admission with rollback and post-move re-verification; `30 s` `retentionGrace` anchored at `max(retiredAt, lastDragEndedAt)` while `activeDrags == 0`; `1 GiB` logical-byte quota across `active + retired`; `startupRecovery()`, `sweepStagingOrphans()`, `sweepRetired()`, `shutdownCleanup()`, and fd-verified `canOffer()`.
- **`Sources/poros/main.swift` & `Sources/QuickDrop/main.swift`:** CLI opens/stages sources before creating spool dirs or launching `Poros.app`, releases `.lock` without deleting staging on `Failure.unknown`, outputs filenames for `poros list` and `{id, name, size, method}` for `poros list --json`, and bumps version to `0.3`. GUI wires `MiniDragSource` and `ClipTableView` `NSDraggingSource` drag start/end callbacks into `Shelf.beginDrag`/`endDrag`, runs a 1 s GC timer, and calls `shutdownCleanup()` on `applicationWillTerminate`.

### 11.2 Snapshot consistency, metadata, and retention policies

- **Snapshot consistency limitations:** `fclonefileat` creates a kernel point-in-time CoW clone of the opened `srcFD` inode. When falling back to `descriptorCopy` (`EXDEV`, `ENOTSUP`, `EOPNOTSUPP`), `SpoolStager` reads from `srcFD` in 256 KiB `pread` chunks: concurrent in-place writes to the source during `descriptorCopy` can yield torn/mixed bytes across chunks, and source growth past `128 MiB` (`maxCopyBytes`) or `1 GiB` (`maxTotalBytes`) aborts and rolls back the batch. Source descriptors are always closed before IPC or exit.
- **Metadata, ACL, flags, resource-fork, and xattr policy:**
  - `com.apple.quarantine` is preserved (`fclonefileat` native; up to 64 KiB `fgetxattr`/`fsetxattr` on `descriptorCopy`).
  - `com.apple.ResourceFork` and all non-quarantine user-removable xattrs are stripped (`fremovexattr`); kernel-managed `com.apple.provenance` remains where enforced by macOS.
  - ACLs are omitted (`CLONE_ACL` omitted).
  - BSD flags are cleared (`fchflags(dstFD, 0)`) and verified clear of `UF_IMMUTABLE | UF_APPEND | SF_IMMUTABLE | SF_APPEND`; staged mode is `0o400`, `st_nlink == 1`.
- **Bounded retention and quota policy:**
  - `retentionGrace = 30.0 s` after `max(retiredAt, lastDragEndedAt)` while `activeDrags == 0` (plus immediate deletion of session objects on normal GUI quit).
  - A finite `30 s` retention grace covers typical delayed browser/Finder/Mail reads after drag completion or clear/remove/eviction, and does **not** guarantee compatibility with indefinitely delayed readers.
  - `maxCopyBytes = 128 MiB` per fallback copy; `maxTotalBytes = 1 GiB` logical quota across `active + retired`.
- **Unattended CLI TCC behavior:** `openSourceWithTimeout` bounds `open()` at `10 s` so a detached CLI process blocked in `tccd` `AUTHREQ_PROMPTING` fails closed with exit `4` (`timedOut: true`) instead of hanging indefinitely.
- **Residual same-account threat model:** `0700`/`0600` spool and socket permissions isolate other macOS user accounts only and do **not** authenticate processes running under the same UID. Any same-UID process can still connect to `ipc` (`list`, `clear`, `remove`), stage readable files, or impersonate an ad-hoc server.

### 11.3 Production automated verification and benchmark comparison

All automated production checks ran on macOS 27.0.1 (26A434), `arm64`, Swift 6.4.2, ad-hoc signed `build/Poros.app` (`codesign --verify --strict --deep` passed, zero entitlements):

- `swift test`: **25/25 passed** (16 `PorosTests` + 9 `SpoolTests` covering descriptor validation, FIFO `O_NONBLOCK`, `fclonefileat`, `descriptorCopy` cap, metadata/quarantine/ACL/flag/resource-fork hardening, source independence, Protocol v3 bidirectional incompatibility without restart, IPC/spool-boundary escapes, atomic batch rollback, 6x cold-start concurrency, active drag pinning, retention grace, orphan/startup recovery, shutdown cleanup, and logical-byte quota).
- `zsh verification/install.zsh`: passed (`Installation checks passed`).
- `python3 verification/smoke.py`: passed (`CLI smoke passed`), including regular-file staging, directory rejection (exit `7`), fresh snapshot IDs on re-add, and `{id, name, size, method}` JSON schema.
- `python3 verification/yazi.py` (recorder, `--live`, `--denied`, `--limit`): all 4 modes passed against Yazi 26.9.1.
- General pasteboard `NSPasteboard.general.changeCount` remained unchanged at `588` before and after tests.
- Production `verification/benchmark-spool.py` vs `spool-probe` baseline (same host, ad-hoc build):

| Metric | `spool-probe` baseline | Production (`build/Poros.app`) | Notes |
| --- | ---: | ---: | --- |
| Cold-start `add` (1 MiB, `n=3` median) | 263.185 ms | 311.759 ms | Min 254.331 ms; includes SwiftUI + `NSStatusItem` panel init |
| Warm `add` 4 KiB (`n=15` median) | 10.916 ms | 19.002 ms | Includes `pairedApp()` + `NSRunningApplication` PID check + SwiftUI update |
| Warm `add` 1 MiB (`n=15` median) | 9.765 ms | 20.388 ms | Constant-time w.r.t. file size |
| Warm `add` 10 MiB (`n=10` median) | 9.860 ms | 22.442 ms | Constant-time CoW clone |
| Warm `add` 100 MiB (`n=5` median) | 10.807 ms | 23.239 ms | Constant-time CoW clone; CLI peak RSS 8.42 MiB (`8,830,976 B`) |
| Batch 20 x 1 MiB warm `add` (`n=5` median) | 23.776 ms | 36.812 ms | — |
| GUI RSS idle / 20 x 1 MiB (`ps -o rss=`) | 49,008 / 53,712 KiB | 63,984 / 66,336 KiB | +2,352 KiB delta for 20 x 1 MiB entries |
| Cross-volume `EXDEV` 10 MiB copy (`n=5` median) | 21.964 ms | 31.340 ms | APFS DMG -> `$TMPDIR/poros` |
| Protected folders (Desktop/Documents/Downloads, FDA off) | exact SHA-256 match | exact SHA-256 match | Mode `0o400`, `nlink=1`, `method=clone`, zero GUI grants |

### 11.4 Remaining release limitations

- **Interactive native drag verification (human required):** Detailed Appendix B receiver filename/byte/SHA-256 hashes (Safari/`verification/receiver.html`, Finder, Mail drafts, 10 s delay + `clear`, `Esc` cancel with FDA off) remain deferred by maintainer instruction and must be executed manually before public release claims.
- **Same-UID socket authentication:** Ad-hoc builds cannot enforce team-anchored peer verification; same-account clients remain untrusted.
- **Deferred scope:** Directory staging, remote volumes, persistent collections, and public binary distribution remain out of scope / unauthorized.

## CLI Put authority decision

The maintainer approved an explicit CLI snapshot release path for issue #12. Protocol v4 pairs a successful Put reply with read-only descriptors for verified active snapshots. Selection and descriptor opening run on the shelf's serialized queue. After the CLI receives the descriptors, removal, eviction, and shutdown can unlink the spool entries without interrupting the copy.

The invoking CLI opens the local destination directory and publishes copies with exclusive rename. The GUI receives no destination path and opens no original path for Put. The same-UID socket trust boundary covers export. A same-account caller can request staged bytes. Spool leases would have added new retention and shutdown rules, and server-side copies would have exercised the GUI's authority over the destination.
