# Issue #1: Prove FDA-free file handoff and secure local IPC on macOS

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Native ID: `6846864053`
- State: `closed` (state_reason: completed)
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-07T13:16:16Z` | Updated: `2026-12-15T17:38:45Z` | Closed: 2026-12-15T17:38:45Z
- Labels: [enhancement](../../labels/13367224823.json)
- Milestone: _null_

## Body

##### Goal

Establish whether Poros can replace implicit clipboard ingestion with explicit CLI-to-GUI handoff while retaining native file-URL drag-out, without Full Disk Access (FDA) in either the terminal or GUI. This is a feasibility spike and decision gate, not a production IPC implementation.

##### Baseline and rationale

Poros and upstream share revision [97bc3b4](https://github.com/curedbylethe/poros/commit/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022). The [current store](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/Sources/QuickDrop/main.swift#L77-L155) reads the general pasteboard on startup and polls it every 0.5s. The [upstream README](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/README.md#L190-L200) reports silent drag failure on macOS 27.2 for TCC-protected files when the app lacks read access. That does not establish a universal FDA requirement. Removing clipboard monitoring does not grant filesystem access.

##### Experiments (disposable fixtures only)

- [ ] Inventory actual OS/build availability: macOS 13 minimum from Package.swift and the OS build corresponding to upstream's 27.2 report; record untested versions rather than extrapolate. Record signing identity, entitlements, launch mechanism, hardware, terminal and GUI consent state, destination versions.
- [ ] Start with an unprotected user-owned known-content regular file. Launch the GUI via Launch Services, not a development shell. Compare clipboard baseline, path-only IPC, transient implicit-scope bookmark, exact-bundle document-open delivery and explicit read-only GUI open-panel selection. Test sandbox on/off, FDA off in terminal and GUI. Verify GUI metadata/read separately from recipient read.
- [ ] After CLI exits, drag from mini and full into a controlled receiver; verify original filename and actual byte hash. Then smoke-test Finder, Mail draft, local browser upload input and an authorized Teams draft without transmitting data. Record cancellation, delayed reads and removal during drag.
- [ ] Repeat smallest informative cases for Desktop, Documents, Downloads, external volume and POSIX-denied fixtures. Vary terminal-only vs GUI-only folder consent, denied consent and explicit selection. Test directories, multiple files, symlinks, rename/delete/replacement and unmounted volume. Document the failing boundary, supported locations/volumes and scope lifetime. Do not equate stat success or valid URL with readable destination bytes. Directory grants may include descendants; reject directory inputs if their disclosure/access policy cannot be established.
- [ ] Prototype a short, user-private Unix stream endpoint first. Use system-derived runtime location, safe ownership/mode/type checks, no untrusted TMPDIR override, bounded sockaddr length, bidirectional kernel peer UID checks and a lifetime lock. For sandboxed GUI, validate a genuinely provisioned App Group, entitlement/signing requirements, path length and discovery for the bundled CLI invoked from a shell. Test local ad-hoc/development and intended signed configuration, unrelated clients, synthetic same-user impostor and other-account cases.
- [ ] Explicitly decide same-user threat model: UID is account identity, not Poros identity or evidence of human intent. GUI must not become a confused deputy with broader authority than the initiating client. No automatic release, broad grants, FDA workaround, secrets in logs or persistent capabilities. If transmitting bookmarks/capabilities or requiring same-user path confidentiality, prove the receiver identity before any sensitive payload; compare signed XPC if socket authentication cannot be established using supported public APIs. XPC signing checks apply to incoming messages; an outgoing first message can reach an untrusted peer. Test a non-sensitive authenticated handshake and connection/reconnection behavior with synthetic data; never send a capability on an unverified connection or downgrade signed trust to UID-only. If safe authentication cannot be demonstrated, do not ship capability transfer.
- [ ] Test simultaneous cold launch, focus preservation, exact-bundle selection (disable running-app substitution), conflicting installed versions, stale endpoints and app crashes. Establish a preliminary latency/idle-wakeup baseline; no clipboard polling when disabled.

##### Acceptance / decision record

- [ ] Reproducible matrix and minimal prototype, including ordinary files reaching real destinations with original names and FDA off after the CLI exits. Record actual observed results, limitations and failures rather than marking untested cases passed.
- [ ] Choose the simplest proven transport, supported OS/location/volume matrix, sandbox/authority policy, signer and endpoint trust requirements; document why alternatives are unnecessary or failed. Prefer sandboxed GUI if useful explicit handoff is proven. Unsandboxed no-FDA fallback with disclosed location limits requires explicit maintainer approval. If protected locations require selection or are unsupported, say so; do not silently broaden privileges.
- [ ] Record decisions, unresolved gates, source revisions/licenses and implementation constraints in repository decision documentation (and GAPS.md if used by the engineering workflow).
- [ ] Stop before production protocol work if the access or trust gate fails; report blocker and reduced-scope options for maintainer decision. No public binary distribution decision in this issue.

##### References

- [Native URL drag writers](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/Sources/QuickDrop/main.swift#L322-L380)
- [Apple: Accessing files from the macOS App Sandbox](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)
- [Apple: App Groups entitlement and IPC constraints](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups)
- [Apple: NSXPCConnection signing requirements](https://developer.apple.com/documentation/foundation/nsxpcconnection/setcodesigningrequirement(_:))
- [Apple DTS: outgoing XPC messages and untrusted peers](https://developer.apple.com/forums/thread/837286)
- [Apple: running application substitution](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/allowsrunningapplicationsubstitution)

##### Local acceptance evidence (unmerged prototype, 2026-12-13)

- [x] Local prototype evidence only. macOS 27.0.1 (26A434), arm64, ad-hoc local.poros via Launch Services. Two simultaneous cold adds reached one shelf. Ordinary files and a directory under /private/tmp passed GUI admission. A mode-000 file failed atomically with exit 4.
- [ ] Repeat with FDA confirmed off for both processes. Terminal FDA was enabled and GUI FDA unknown. Verify GUI reads and original recipient hashes after CLI exit from both surfaces, including protected locations and denial. No destination has passed yet.
- [ ] Resolve sandbox, signer, same-user impersonation and confused-deputy risks before release. Only local prototype use is approved. Path checks cannot authenticate code.


## Conversation Transcript

_No comments._
