# Issue #2: Implement a CLI-first in-memory shelf with clipboard monitoring off by default

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Native ID: `6846876409`
- State: `closed` (state_reason: completed)
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-07T13:16:54Z` | Updated: `2026-12-15T17:38:46Z` | Closed: 2026-12-15T17:38:46Z
- Labels: [enhancement](../../labels/13367224823.json)
- Milestone: _null_

## Body

##### Goal
Replace implicit general-pasteboard ingestion with explicit local CLI commands. Retain the native AppKit file-URL drag UX, single menu-bar GUI owner and 20-item bounded in-memory shelf.

**Blocked by #1:** implement only the proven transport, authority and signing policy from that spike. Do not treat a path or a successful IPC call as a file grant.

##### Scope
- Split the current ClipboardStore into a serialized shelf/admission owner and optional clipboard adapter; separate GUI and small SwiftPM CLI executables with a shared wire-contract target. No daemon, persistent file list, login item or third-party dependency needed.
- Fresh install must never initialize, read, poll or write NSPasteboard.general. Clipboard import is explicitly enabled, baselines changeCount without importing previous contents, and stops/discards its timer on disable. Persist only the opt-in setting if needed. Retain native drag pasteboard (distinct from general clipboard).
- CLI: add -- PATH…, add --stdin0, show, hide, list [--json], remove ID, clear, status [--json], help. Preserve argv boundaries, resolve paths against captured cwd, reject malformed/oversized NUL input; document UTF-8 limits and reject lossy conversion. No shell evaluation. Silent successful mutations, stdout for results, stderr for escaped diagnostics and stable exit/error codes. Only add/show auto-launch; stopped queries do not launch, hide/clear are harmless, unknown IDs fail. Distinguish busy/starting/untrusted/incompatible from stopped.
- Proposed wire contract if Unix socket survives #1: one length-prefixed UTF-8 JSON request/reply per connection, version and correlation ID, bounded frame (initial 64 KiB), strings/nesting, concurrent clients, queues and deadlines, 256 raw operands and 20 distinct entries; bound replies too. Use proven peer authentication before disclosure. No automatic replay after mutation transmission; lost reply means unknown outcome. Success only after commit.
- Single owner with private runtime endpoint, safely opened lifetime lock, no unsafe stale-node cleanup or split shelves. Connect first, exact-bundle Launch Services startup with running-app substitution disabled, nonactivating configuration and bounded readiness wait. No silent restart during upgrade.
- GUI-context admission: local regular files and proven directories only, reject special files/nonlocal URLs/dangling links. Resolve symlinks with filesystem semantics (not lexical collapse of link/..), display resolved name, preserve hard-link names, record reliable identity; reject unsupported identity/volume cases. Deduplicate batches in first occurrence order, validate all before mutation, reject &gt;20 distinct inputs, prepend batch in order and evict old entries above cap. Stable opaque session IDs on reorder; new ID on explicit re-add of replacement. Serialize commits and list snapshots. Clipboard adapter uses same policy.
- Retain scoped URL/lease when proven and release on eviction/remove/clear/quit or end of active drag. Snapshot and validate entire offered set before drag, fail visibly if missing/inaccessible/replaced; do not promise race-free URL delivery. No file modifications, copying into temporary storage, content previews, telemetry or persistent capabilities. Keep drag release user-initiated. Mini currently offers all items; explicitly show count and all-items meaning, and if unclear require selection in full view for multiple items.
- Preserve mini/full close behavior; CLI hide hides both; add reveals mini and show presents full without stealing terminal focus in normal operation. Consent prompts are an explicit exception. Review existing makeKey behavior.

##### Acceptance
- [ ] Add SwiftPM tests for admission/order/cap/atomic failures/IDs, argv and stdin0 edge cases (spaces, newline, leading dash, invalid encoding), error codes and versioned protocol bounds.
- [ ] Exercise concurrent clients, partial headers, timeout/backpressure, disconnected reply, stale/wrong-owner endpoints, conflicting versions, simultaneous cold adds and app restart. No UI-thread blocking or silent partial mutation.
- [ ] Verify fresh default does not touch general pasteboard or run polling timer; optional clipboard import only receives subsequent file URL changes. CLI add leaves clipboard unchanged.
- [ ] Verify both drag surfaces against #1's supported destination/permission matrix including recipient bytes after CLI exit, cancellation, stale identities, selected snapshot, no source modification and no surprise multi-file disclosure.
- [ ] Build/test with swift build, swift test and ./build.sh; record real macOS focus and drag tests and gaps. No FDA workaround or unapproved broader access.
- [ ] Update AGENTS.md/CLAUDE.md and relevant documentation to supersede inherited clipboard-first, FDA and sandbox assumptions; preserve upstream MIT attribution.

##### References
[Current shelf](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/Sources/QuickDrop/main.swift#L77-L155) · [Native drag writers](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/Sources/QuickDrop/main.swift#L322-L380) · [App lifecycle](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/Sources/QuickDrop/main.swift#L652-L715).

Keep the implementation proportional to a 20-item shelf. Do not introduce a general RPC framework or speculative integrations. Carry #1's decision record and outstanding gates into the implementation plan.

##### Local acceptance evidence (unmerged prototype, 2026-12-13)

- [x] Local prototype tests cover stdin0, session IDs, replacement, atomic errors, lifecycle commands, JSON, frame limits, busy clients, cold starts and lost replies. SwiftPM build, tests, ad-hoc bundle and strict signature checks passed locally. No CI result claimed.
- [x] Live CLI smoke verified stopped queries, simultaneous startup, GUI admission, status, list, show/hide acknowledgments, removal, clear and denial. Terminal FDA was enabled.
- [ ] Verify actual focus, both native drag sources and receiver hashes under #1, conflicting installs, wrong-owner endpoints, upgrade behavior and permission boundaries. The prototype has no optional clipboard adapter.


## Conversation Transcript

_No comments._
