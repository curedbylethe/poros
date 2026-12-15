# Poros engineering notes

Poros is a local SwiftPM prototype using CLI-owned APFS snapshot staging (Candidate E, Protocol v4). Read README.md, verification/README.md, and verification/decision-record.md before changing permissions, spool lifecycle, IPC, or drag behavior. Retain the upstream MIT license.

- Sources/poros/main.swift validates and opens regular local files before creating spool directories or starting the GUI (only for add or show), stages snapshots via SpoolStager, prints staged filenames (`list`) or `{id, name, size, method}` (`list --json`), copies selected snapshots with `put`, and leaves staging cleanup to GUI GC on lost reply (exit 8).
- Sources/PorosCore/Spool.swift owns SpoolPolicy (256 operands, 20 entries, 128 MiB fallback copy cap, 1 GiB logical quota, 30 s retention grace, 10 s open timeout), SpoolLayout, descriptor-relative verification, `fclonefileat` cloning, `EXDEV`/`ENOTSUP`/`EOPNOTSUPP` descriptor copy fallback, and `0o400`/xattr/flag/ACL hardening (`com.apple.quarantine` preserved; `com.apple.ResourceFork` and custom xattrs stripped).
- Sources/PorosCore/Protocol.swift and Socket.swift own Protocol v4 (`StagedRef`/`ListedItem`, read-only Put descriptors, no original or destination paths on wire), private per-user Unix socket, peer UID checks, and strict version rejection without restart.
- Sources/PorosCore/Shelf.swift owns off-main batch validation, atomic `renameat` admission with rollback, `staged`/`active`/`retired` states, active-drag pinning, logical-byte quota, startup recovery, orphan GC, and shutdown cleanup.
- Sources/QuickDrop/main.swift manages nonactivating AppKit panels and SwiftUI, native `NSURL` copy-only drag writers, `NSDraggingSource` drag pinning callbacks, periodic GC, and shutdown cleanup.
- Do not use the general clipboard, poll for files, persist paths, accept directories, or request FDA/TCC/bookmarks/App Groups. Keep the 20-entry limit.
- Unsandboxed UID-only use is approved only for local experiments; same-UID callers are unauthenticated under ad-hoc signing. Native Appendix B drag receipt verification remains pending human capture.
- Run swift build, swift test, and ./build.sh after changes affecting the local app. Quit the old GUI first (`pkill -x Poros`). Sign the nested poros-cli before build/Poros.app. Keep build/poros as a link. Run zsh verification/install.zsh and python3 verification/smoke.py with the app stopped.
- Keep examples/yazi/poros.yazi a native argv adapter. Test with python3 verification/yazi.py. Never edit user configuration during installation.
