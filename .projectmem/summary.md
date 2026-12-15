# projectmem - poros

_Last updated: 2026-12-15_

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
- [DONE] #0021 Portal manifest grows beyond five visible rows on tall displays. [Sources/QuickDrop/ManifestView.swift:409] (fixed)
- [DONE] #0020 PR #9 focus fix at 7587d4e draws the no-selection outline under the scroll view and row cells. At d20ecc4 an offscreen render of real ManifestRootView changed zero pixels on focusing the populated table with no selection. [Sources/QuickDrop/ManifestView.swift:595] (fixed)
- [DONE] #0019 PR #9 Appendix B instructions refer to the removed All N mini label. The redesigned transfer surface is the mini panel body. [verification/README.md:50] (fixed)
- [DONE] #0018 PR #9 manifest loses stable-ID selection when reloadData emits selection change. Remove A after selecting C in A/B/C and C becomes deselected. [Sources/QuickDrop/ManifestView.swift:362] (fixed)
- [DONE] #0017 PR #9 SVG generator discards unsupported command letters. A relative line can pass validation and silently change generated app geometry. [Tools/generate-assets.swift:18] (fixed)
- [DONE] #0016 PR #9 manifest table focus disappears with zero selected rows. Native focus ring is disabled and custom outlines require selection. [Sources/QuickDrop/ManifestView.swift:324] (fixed)
- [DONE] #0015 PR #9 custom drag previews pass screen coordinates to NSView.beginDraggingSession, which requires source-view coordinates. Footer previews start offset from the pointer. [Sources/QuickDrop/Controls.swift:15] (fixed)
- [DONE] #0014 PR #9 mini handle cannot start file drags: MiniDragView.shelf is never assigned, so mouseDragged exits at let shelf. [Sources/QuickDrop/Controls.swift:387] (fixed)
- [DONE] #0012 GitHub refused feature branch push because OAuth App lacks workflow scope for .github/workflows/macos.yml. (fixed)
- [DONE] #0011 Issue #3 review 15d7ec0. Command substitution strips trailing newlines from readlink targets. A mismatched CLI link passes upgrade and uninstall checks. [install.sh:34] (fixed)
- ...and 8 older fixed issues not shown (`pjm search`, or `get_issue(issue_id)` via MCP)

## Decisions
- Use the researched per-user Unix stream socket for the local CLI slice. Keep existing unsandboxed build with a new bundle ID, no FDA requirement and no clipboard input. Receiver access remains unproven.
- Maintainer approved local prototype only on existing unsandboxed UID-only socket. No new grants. Release blocked on authority decision and FDA-off recipient hashes.
- Adopt Candidate E (CLI-owned APFS snapshot staging, Protocol v3, 30s grace, 128 MiB copy cap, 1 GiB quota, filename/descriptor list). Keep Poros.app packaging, zero GUI entitlements/FDA, and Helix constant commands. Same-UID socket auth and Appendix B hashes remain release-blocking. [Sources/PorosCore/]

## Notes
- gotcha: On macOS 27, ad-hoc sandboxed app App Group containerURL resolves but writes fail EPERM; ad-hoc wired signing has only a cdhash designated requirement, so team-anchored XPC/audit-token peer identity needs a real signing identity.
- gotcha: Launch Services document-open sandbox extension grants content read and covers directory descendants, but grants follow the path across regular-file replacement; symlink swap and retained POSIX-denied files remain denied. Security-scoped bookmarks follow inode/rename and are revoked by...
- Decision record verification/decision-record.md documents issue #1 authority gates: path-only IPC still fails for sandboxed content access and same-account socket trust; recommended signed sandboxed GUI with OS-mediated grants remains pending maintainer approval. Native recipient receipt with... [verification/decision-record.md]
- gotcha: macOS TCC can make access(R_OK) return 0 while open() fails EPERM; Shelf admission and GUI drag validation using access/metadata are not content-read authority. access-check helper reproduces the divergence.
- gotcha: Sandboxed app Launch Services document-open reads Desktop/Documents/Downloads without FDA (cold/warm, exact hashes), but sender is unauthenticated, sender completion is not admission ack, implicit grant follows path replacement and stopAccessing does not revoke it.
- Protected-file follow-up recorded in verification/decision-record.md: maintainer-reported unsandboxed admission/no-prompt + protected drag failure + /private/tmp success; automated sandboxed doc-open protected reads passed; native drag recipient hashes still manual/unverified. Production files... [verification/decision-record.md]
- Spool-probe feasibility (verification/spool-probe/) verified CLI fclonefileat staging for Desktop/Documents/Downloads without FDA, GUI TCC, bookmarks, App Groups, or paid signing; interactive native drag hashes remain manual in Appendix B. [verification/decision-record.md]
- gotcha: open/openat without O_NONBLOCK hangs indefinitely on a FIFO before fstat runs; also unsandboxed ad-hoc CLI under launchd triggers tccd AUTHREQ_PROMPTING for Desktop instead of immediate EPERM. [verification/spool-probe/SpoolCommon.swift:235]
- gotcha: xctest default umask(0o022) races bind() vs chmod(0o600) in concurrent cold-start tests unless umask(0o077) is set like PorosGUI; Launch Services also needs ~0.25s settle after pkill -x Poros before immediate cold relaunch. [Tests/PorosCoreTests/PorosTests.swift:309]
- New feature: feat: redesign Poros GUI with Oblique Cut identity [Sources/QuickDrop/Controls.swift]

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
