# projectmem - poros

_Last updated: 2026-12-22_

## Project purpose
**[日本語のドキュメントは README_ja.md にあります →](README_ja.md)**

## Recent issues
- [OPEN] #0034 Direct invocation of build/Poros.app/Contents/MacOS/poros-cli rejects pairing for existing status, while the supported build/poros symlink and relocated bundle in smoke pass. [Sources/poros/main.swift:17] (open)
- [OPEN] #0029 Yazi verification recorded no argv call after simulated keypress on the Put release-based worktree; investigate harness timing. [verification/yazi.py:110] (open)
  - Failed attempt: On release stack 7df59a0, installer and CLI smoke passed but the Yazi PTY first Yank assert at line 172 saw no argv call.
- [OPEN] #0013 Overlapping Poros installs can move and delete the first successful app, leaving its PATH symlink dangling. [install.sh:57] (open)
- [OPEN] #0006 Mounted network paths passed admission and could block AppKit drag validation. Restrict prototype to local volumes. (open)
  - Partial attempt: ClipItem rejects volumes lacking MNT_LOCAL. swift test passed 15 tests on local volume. No remote mount exercised. realpath and drag checks can still block.
- [OPEN] #0005 PR #4 accepts any same-UID socket, ignores Launch Services errors, and can drag a partial table selection when a file changes. (open)
  - Partial attempt: Checked socket peer PID and bundle before transmission, disabled launch substitution, snapshot drag selection and validate entire set. Live smoke passed. Signer authentication and interactive drops remain unverified.
- [OPEN] #0002 Full panel opened empty misses inactive mini on first add and can remain open when switching to empty mini. (open)
  - Partial attempt: Show inactive mini on first full-panel admission. Order out full before empty guard. Native verification pending.
- [DONE] #0037 gh pr checks --watch exited zero after a cancelled tap job, which dispatched brew pr-pull before all checks passed [homebrew-tap/.github/workflows/publish.yml] (fixed)
- [DONE] #0036 PR #19 tutorial cleanup clears unrelated Poros shelf entries [README.md:44] (fixed)
- [DONE] #0035 Yazi doctor reports success for append-only Poros y/p bindings shadowed by defaults, and ignores inherited HOME for config fallback. [Sources/poros/Yazi.swift] (fixed)
- [DONE] #0033 PR #17 review found grouped Put checks destination collisions after copying, gives opaque CLI errors, and omits --as-dir shell completions. [Sources/PorosCore/Put.swift:109] (fixed)
- [DONE] #0032 Filename validation uses Swift Character matching for slashes, so a slash joined to a combining mark can evade the path separator check. [Sources/PorosCore/Spool.swift:86] (fixed)
- [DONE] #0031 Yazi PTY Put error check expected a long contiguous string, but native notifications draw and resize across terminal frames. [verification/yazi.py:182] (fixed)
- [DONE] #0030 Put's 0700 staging directory and 0600 copies inherit ACLs from destination, so another principal can retain read access despite private mode bits. [Sources/PorosCore/Put.swift:114] (fixed)
- [DONE] #0028 GitHub #12 adds CLI Put and needs approval for snapshot handoff across concurrent shelf changes and shutdown. [Sources/PorosCore/Protocol.swift:22] (fixed)
- [DONE] #0027 A running Poros can outlive the removal of its executable during Homebrew uninstall or old-keg cleanup. [Sources/QuickDrop/main.swift:490] (fixed)
- [DONE] #0026 Poros handles AppKit Quit but SIGTERM bypasses the delegate, leaving staged files for the next startup cleanup. [Sources/QuickDrop/main.swift:228] (fixed)
- ...and 22 older fixed issues not shown (`pjm search`, or `get_issue(issue_id)` via MCP)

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
- Yazi integration installs from Poros.app with exclusive publication. Doctor checks inherited PATH, the PTY-tested Yazi 26.9.1, bundled plugin bytes, and static Yank/Put keymap conflicts. Users merge the printed bindings.
- GUI drag-in stages user-dropped local regular files and NSFilePromiseReceiver promised files directly via SpoolStager on both Transfer Manifest and Mini Panel (including empty Mini Panel via menu bar Show mini window). Protocol v4 IPC remains path-free; Poros.app keeps zero entitlements, no FDA...

## Notes
- Verified the public Poros v1.0.0 release has no uploaded binaries. A clean isolated Homebrew prefix tapped curedbylethe/tap from GitHub, built the published formula, passed brew test with bundle signature validation, and printed poros 1.0.0.
- Local feat/poros-quit commit 4e4ff23 adds blocking quit. 30 Swift tests, app build, installer and Yazi checks passed. Smoke verified already stopped, invalid args, rejection of another Poros bundle, and immediate snapshot cleanup after paired quit. Fish syntax check unavailable.
- Published Poros v1.0.1 at b5e952d and source-only tap commit ac4c82a without moving v1.0.0. All 30 Swift tests passed. Verified the public formula builds, passes brew test, reports 1.0.1, and gracefully quits during an actual isolated brew uninstall.
- Merge: Package Yazi integration with Poros Yank and Put
- gotcha: Yazi 26.9.1 ships a single-key ; binding in the manager. Poros ; y and ; p should be in prepend_keymap so the default ; does not take precedence. [Sources/poros/Yazi.swift]
- New feature: Add Yazi integration install and doctor commands [Sources/poros/Yazi.swift]
- Published Poros v1.0.2 at c207fd5 after merging PRs #18–20. Verified 34 Swift tests, signed app and versions, installer, live CLI smoke, and an unchanged Yazi 26.9.1 PTY rerun. Tap update is PR #12.
- Pre-defork GitHub ID 1486028308: verified Hypomnema forge-history at 8b25831 (5 issues, 13 PRs, 8 comments, 4 reviews), published branch to origin, and tested all-ref bundle recovery under build/defork-1486028308. Detach awaits GitHub Settings confirmation.
- Merge: docs: credit clip-scylf and link Poros GitHub history
- GitHub self-service detachment succeeded for curedbylethe/poros (ID 1486028308 unchanged, fork=false). Verified original branches, tags, 3 release IDs, native issue/PR IDs and content, and forge-history at 8b25831. Published upstream attribution and archive links in docs commit 1cb5663.

## Key files
- `Sources/QuickDrop/main.swift`
- `Sources/QuickDrop/ManifestView.swift`
- `build.sh`
- `README.md`
- `README_ja.md`
- `Sources/QuickDrop/Controls.swift`
- `verification/yazi.py`
- `AGENTS.md`
- `Sources/PorosCore/Spool.swift`
- `llms.txt`
- `Sources/QuickDrop/MiniView.swift`
- `Sources/PorosCore/Put.swift`
- `CLAUDE.md`
- `verification/install.zsh`
- `install.sh`
- `.github/workflows/macos.yml`
- `verification/decision-record.md`
- `Tools/generate-assets.swift`
- `Sources/poros/Yazi.swift`
- `Resources/AppIcon.png`

## Open questions
- None logged yet.
