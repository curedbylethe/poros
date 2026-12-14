# projectmem - poros

_Last updated: 2026-12-14_

## Project purpose
**[日本語のドキュメントは README_ja.md にあります →](README_ja.md)**

## Recent issues
- [OPEN] #0013 Overlapping Poros installs can move and delete the first successful app, leaving its PATH symlink dangling. [install.sh:57] (open)
- [OPEN] #0006 Mounted network paths passed admission and could block AppKit drag validation. Restrict prototype to local volumes. (open)
  - Partial attempt: ClipItem rejects volumes lacking MNT_LOCAL. swift test passed 15 tests on local volume. No remote mount exercised. realpath and drag checks can still block.
- [OPEN] #0005 PR #4 accepts any same-UID socket, ignores Launch Services errors, and can drag a partial table selection when a file changes. (open)
  - Partial attempt: Checked socket peer PID and bundle before transmission, disabled launch substitution, snapshot drag selection and validate entire set. Live smoke passed. Signer authentication and interactive drops remain unverified.
- [OPEN] #0002 Full panel opened empty misses inactive mini on first add and can remain open when switching to empty mini. (open)
  - Partial attempt: Show inactive mini on first full-panel admission. Order out full before empty guard. Native verification pending.
- [DONE] #0012 GitHub refused feature branch push because OAuth App lacks workflow scope for .github/workflows/macos.yml. (fixed)
- [DONE] #0011 Issue #3 review 15d7ec0. Command substitution strips trailing newlines from readlink targets. A mismatched CLI link passes upgrade and uninstall checks. [install.sh:34] (fixed)
- [DONE] #0010 Live Yazi PTY first cold admission finished after the 3s shelf assertion (running 1). (fixed)
- [DONE] #0009 Yazi 26.9.1 selected values lack .spec. Batch add fails at poros.yazi/main.lua:4 in the PTY test. (fixed)
- [DONE] #0008 Installed CLI status returns launch failure under disposable My Apps during verification/install.zsh. (fixed)
- [DONE] #0007 Poros panel stays in cmux when user switches to Safari. Check Spaces and fullscreen behavior. (fixed)
- [DONE] #0004 Concurrent clients can observe a socket before chmod or a crash can leave that mode behind. Guard stale cleanup against unexpected nodes. (fixed)
- [DONE] #0003 XCTestCase.bind shadows Darwin.bind in socket recovery test. (fixed)
- [DONE] #0001 Socket.swift fails to compile when copying signed CChar into raw address bytes. (fixed)
- [DONE] #legacy_1950 Legacy issue: Fix mini window transition animation (fixed)

## Decisions
- Use the researched per-user Unix stream socket for the local CLI slice. Keep existing unsandboxed build with a new bundle ID, no FDA requirement and no clipboard input. Receiver access remains unproven.
- Maintainer approved local prototype only on existing unsandboxed UID-only socket. No new grants. Release blocked on authority decision and FDA-off recipient hashes.
- Adopt Candidate E (CLI-owned APFS snapshot staging, Protocol v3, 30s grace, 128 MiB copy cap, 1 GiB quota, filename/descriptor list). Keep Poros.app packaging, zero GUI entitlements/FDA, and Helix constant commands. Same-UID socket auth and Appendix B hashes remain release-blocking. [Sources/PorosCore/]

## Notes
- gotcha: Sandboxed macOS app sees confstr(_CS_DARWIN_USER_TEMP_DIR) as its container temp, not unsandboxed user temp; a sandboxed GUI cannot reach the current unsandboxed CLI Unix socket by the same path.
- gotcha: On macOS 27, ad-hoc sandboxed app App Group containerURL resolves but writes fail EPERM; ad-hoc wired signing has only a cdhash designated requirement, so team-anchored XPC/audit-token peer identity needs a real signing identity.
- gotcha: Launch Services document-open sandbox extension grants content read and covers directory descendants, but grants follow the path across regular-file replacement; symlink swap and retained POSIX-denied files remain denied. Security-scoped bookmarks follow inode/rename and are revoked by...
- Decision record verification/decision-record.md documents issue #1 authority gates: path-only IPC still fails for sandboxed content access and same-account socket trust; recommended signed sandboxed GUI with OS-mediated grants remains pending maintainer approval. Native recipient receipt with... [verification/decision-record.md]
- gotcha: macOS TCC can make access(R_OK) return 0 while open() fails EPERM; Shelf admission and GUI drag validation using access/metadata are not content-read authority. access-check helper reproduces the divergence.
- gotcha: Sandboxed app Launch Services document-open reads Desktop/Documents/Downloads without FDA (cold/warm, exact hashes), but sender is unauthenticated, sender completion is not admission ack, implicit grant follows path replacement and stopAccessing does not revoke it.
- Protected-file follow-up recorded in verification/decision-record.md: maintainer-reported unsandboxed admission/no-prompt + protected drag failure + /private/tmp success; automated sandboxed doc-open protected reads passed; native drag recipient hashes still manual/unverified. Production files... [verification/decision-record.md]
- Spool-probe feasibility (verification/spool-probe/) verified CLI fclonefileat staging for Desktop/Documents/Downloads without FDA, GUI TCC, bookmarks, App Groups, or paid signing; interactive native drag hashes remain manual in Appendix B. [verification/decision-record.md]
- gotcha: open/openat without O_NONBLOCK hangs indefinitely on a FIFO before fstat runs; also unsandboxed ad-hoc CLI under launchd triggers tccd AUTHREQ_PROMPTING for Desktop instead of immediate EPERM. [verification/spool-probe/SpoolCommon.swift:235]
- gotcha: xctest default umask(0o022) races bind() vs chmod(0o600) in concurrent cold-start tests unless umask(0o077) is set like PorosGUI; Launch Services also needs ~0.25s settle after pkill -x Poros before immediate cold relaunch. [Tests/PorosCoreTests/PorosTests.swift:309]

## Key files
- `Sources/QuickDrop/main.swift`
- `AGENTS.md`
- `CLAUDE.md`
- `Info.plist`
- `README.md`
- `Resources/AppIcon.icns`
- `Resources/AppIcon.png`
- `build.sh`
- `README_ja.md`
- `llms.txt`
- `examples/yazi/README.md`
- `examples/yazi/copy-files-to-pasteboard.swift`
- `examples/yazi/keymap-snippet.toml`
- `examples/yazi/system-clipboard.yazi/main.lua`
- `27.2`
- `Socket.swift`
- `path.utf8`
- `./build.sh`
- `XCTestCase.bind`
- `Darwin.bind`

## Open questions
- None logged yet.
