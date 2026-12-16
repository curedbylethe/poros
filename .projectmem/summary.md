# projectmem - poros

_Last updated: 2026-12-16_

## Project purpose
**[日本語のドキュメントは README_ja.md にあります →](README_ja.md)**

## Recent issues
- [OPEN] #0029 Yazi verification recorded no argv call after simulated keypress on the Put release-based worktree; investigate harness timing. [verification/yazi.py:110] (open)
- [OPEN] #0013 Overlapping Poros installs can move and delete the first successful app, leaving its PATH symlink dangling. [install.sh:57] (open)
- [OPEN] #0006 Mounted network paths passed admission and could block AppKit drag validation. Restrict prototype to local volumes. (open)
  - Partial attempt: ClipItem rejects volumes lacking MNT_LOCAL. swift test passed 15 tests on local volume. No remote mount exercised. realpath and drag checks can still block.
- [OPEN] #0005 PR #4 accepts any same-UID socket, ignores Launch Services errors, and can drag a partial table selection when a file changes. (open)
  - Partial attempt: Checked socket peer PID and bundle before transmission, disabled launch substitution, snapshot drag selection and validate entire set. Live smoke passed. Signer authentication and interactive drops remain unverified.
- [OPEN] #0002 Full panel opened empty misses inactive mini on first add and can remain open when switching to empty mini. (open)
  - Partial attempt: Show inactive mini on first full-panel admission. Order out full before empty guard. Native verification pending.
- [DONE] #0033 PR #17 review found grouped Put checks destination collisions after copying, gives opaque CLI errors, and omits --as-dir shell completions. [Sources/PorosCore/Put.swift:109] (fixed)
- [DONE] #0032 Filename validation uses Swift Character matching for slashes, so a slash joined to a combining mark can evade the path separator check. [Sources/PorosCore/Spool.swift:86] (fixed)
- [DONE] #0031 Yazi PTY Put error check expected a long contiguous string, but native notifications draw and resize across terminal frames. [verification/yazi.py:182] (fixed)
- [DONE] #0030 Put's 0700 staging directory and 0600 copies inherit ACLs from destination, so another principal can retain read access despite private mode bits. [Sources/PorosCore/Put.swift:114] (fixed)
- [DONE] #0028 GitHub #12 adds CLI Put and needs approval for snapshot handoff across concurrent shelf changes and shutdown. [Sources/PorosCore/Protocol.swift:22] (fixed)
- [DONE] #0027 A running Poros can outlive the removal of its executable during Homebrew uninstall or old-keg cleanup. [Sources/QuickDrop/main.swift:490] (fixed)
- [DONE] #0026 Poros handles AppKit Quit but SIGTERM bypasses the delegate, leaving staged files for the next startup cleanup. [Sources/QuickDrop/main.swift:228] (fixed)
- [DONE] #0025 The published Poros formula still prints prototype and pending FDA-off drag verification caveats after the maintainer completed manual verification. [Formula/poros.rb:20] (fixed)
- [DONE] #0024 Poros build.sh invokes SwiftPM’s manifest sandbox inside Homebrew’s build sandbox. The nested sandbox fails with sandbox_apply: Operation not permitted. [build.sh:6] (fixed)
- [DONE] #0023 Homebrew source formula validation needs an isolated prefix and API cache to avoid writing to the installed Homebrew repository. (fixed)
- ...and 19 older fixed issues not shown (`pjm search`, or `get_issue(issue_id)` via MCP)

## Decisions
- Use the researched per-user Unix stream socket for the local CLI slice. Keep existing unsandboxed build with a new bundle ID, no FDA requirement and no clipboard input. Receiver access remains unproven.
- Maintainer approved local prototype only on existing unsandboxed UID-only socket. No new grants. Release blocked on authority decision and FDA-off recipient hashes.
- Adopt Candidate E (CLI-owned APFS snapshot staging, Protocol v3, 30s grace, 128 MiB copy cap, 1 GiB quota, filename/descriptor list). Keep Poros.app packaging, zero GUI entitlements/FDA, and Helix constant commands. Same-UID socket auth and Appendix B hashes remain release-blocking. [Sources/PorosCore/]
- Maintainer reported FDA-off native receipts passed and approved publishing Poros v1.0.0 as a local-use prototype. Published annotated tag and GitHub release at 9ad7ca4, plus source-only curedbylethe/tap formula at 795d711. Same-UID shelf trust limitation remains.
- Implement poros quit through AppKit using the same bundle and executable path checks as CLI pairing. Wait up to 10 seconds for the paired process to exit. The command uses no IPC protocol change and does not manage Homebrew lifecycle hooks.
- Use a DispatchSource vnode watch on the running GUI executable to go through AppKit Quit when it is deleted, renamed, or revoked. An upgrade that retains the old executable leaves that instance running. No file polling or tap hook.
- Approved GitHub #12 Put: GUI resolves one shelf snapshot and sends verified read-only descriptors via SCM_RIGHTS. CLI owns destination writes and exclusive publication. Reject spool leases and GUI destination writes. [Sources/PorosCore/Protocol.swift]
- Package the Yazi adapter inside signed Poros.app Resources for issue #13. Users explicitly copy the plugin and merge bindings. Native Yazi Put sends the displayed snapshot UUIDs and captured active directory to the CLI. [examples/yazi/poros.yazi/main.lua]
- Put --as-dir accepts one basename under --to or the working directory. The CLI publishes its existing private staging directory with an exclusive rename after all copies succeed. Existing destinations are rejected and stdout keeps the JSON basename array. [Sources/PorosCore/Put.swift:79]

## Notes
- Spool-probe feasibility (verification/spool-probe/) verified CLI fclonefileat staging for Desktop/Documents/Downloads without FDA, GUI TCC, bookmarks, App Groups, or paid signing; interactive native drag hashes remain manual in Appendix B. [verification/decision-record.md]
- gotcha: open/openat without O_NONBLOCK hangs indefinitely on a FIFO before fstat runs; also unsandboxed ad-hoc CLI under launchd triggers tccd AUTHREQ_PROMPTING for Desktop instead of immediate EPERM. [verification/spool-probe/SpoolCommon.swift:235]
- gotcha: xctest default umask(0o022) races bind() vs chmod(0o600) in concurrent cold-start tests unless umask(0o077) is set like PorosGUI; Launch Services also needs ~0.25s settle after pkill -x Poros before immediate cold relaunch. [Tests/PorosCoreTests/PorosTests.swift:309]
- New feature: feat: redesign Poros GUI with Oblique Cut identity [Sources/QuickDrop/Controls.swift]
- Release preparation is in build/release-v1.0.0. Local source tag v1.0.0 points to 9ad7ca4 and local tap commit is 770d4bc. The isolated Homebrew install, formula test, and packaged CLI smoke test passed. No remote writes.
- Maintainer reported all manual FDA-off drag receipt tests passed for local Poros v1.0.0 after using the paired CLI. Raw receipt hashes and per-destination evidence were not supplied. Publication remains on hold.
- Verified the public Poros v1.0.0 release has no uploaded binaries. A clean isolated Homebrew prefix tapped curedbylethe/tap from GitHub, built the published formula, passed brew test with bundle signature validation, and printed poros 1.0.0.
- Local feat/poros-quit commit 4e4ff23 adds blocking quit. 30 Swift tests, app build, installer and Yazi checks passed. Smoke verified already stopped, invalid args, rejection of another Poros bundle, and immediate snapshot cleanup after paired quit. Fish syntax check unavailable.
- Published Poros v1.0.1 at b5e952d and source-only tap commit ac4c82a without moving v1.0.0. All 30 Swift tests passed. Verified the public formula builds, passes brew test, reports 1.0.1, and gracefully quits during an actual isolated brew uninstall.
- Merge: Package Yazi integration with Poros Yank and Put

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
