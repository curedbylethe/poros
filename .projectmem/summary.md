# projectmem - poros

_Last updated: 2026-12-13_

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
- Issue #3 local packaging uses a signed nested poros-cli and PATH symlink. Keep protocol v2 and UID-only prototype constraints. Helix uses constant commands only.

## Notes
- Improve mini window count badge
- Adjust mini window content spacing
- Keep mini window visible with full window
- Expand README and add llms.txt
- Add cross-language README links near the top
- Correct yazi integration docs
- Ship yazi integration files in examples/yazi
- Sync CLAUDE.md and AGENTS.md with the implementation
- Sign the app with a stable identity for macOS 27.2 file drags
- Merge: Keep both Poros panels visible across Spaces and full-screen apps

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
