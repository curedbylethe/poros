# Issue #3: Ship terminal integrations and a matched Poros CLI and GUI installation

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Native ID: `6846903671`
- State: `closed` (state_reason: completed)
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-07T13:18:19Z` | Updated: `2026-12-15T17:38:46Z` | Closed: 2026-12-15T17:38:46Z
- Labels: [documentation](../../labels/13367224797.json), [enhancement](../../labels/13367224823.json)
- Milestone: _null_

## Body

##### Goal

Make Poros usable from everyday terminal workflows without clipboard monitoring or mutation. Deliver a matched, locally installable CLI and GUI bundle with a small Yazi integration and safe shell/editor examples.

**Depends on #1 and #2.** Use only the access, transport, signing and OS/location support policies established in #1 and the implemented CLI contract from #2. Do not work around permission failures by requesting Full Disk Access.

##### Terminal integrations

- [ ] Replace the default Yazi clipboard-based integration with a small adapter that snapshots selected files or falls back to the hovered file, preserves individual argv boundaries and invokes `poros add -- PATH…` using Yazi's process API. Reject unsupported remote/virtual URLs and propagate process and admission failures clearly. Document selection ordering and supported Yazi versions.
- [x] Verify filenames containing spaces, quotes, shell metacharacters, Unicode, newlines and leading dashes, multi-selection and over-limit batches. No shell command interpolation or silent partial admission.
- [x] Document safe shell usage, including `poros add -- "$@"`, shell-expanded globs, `find ... -print0 | poros add --stdin0`, JSON queries and exit/error behavior.
- [x] Provide Helix examples for constant commands such as `:sh poros show` and `:sh poros status`. Only advertise current-buffer add after demonstrating a safe argv or byte-delimited bridge for arbitrary filenames on supported Helix versions; otherwise document the companion-shell workflow. Skip unsaved and nonlocal buffers.
- [x] Document terminal-agnostic operation in cmux and other local terminals. No terminal-specific control APIs, focus injection, SSH path bridging or additional runtime dependency.
- [x] Retire the existing clipboard helper from default setup after direct invocation is proven. Clearly explain that adding to Poros no longer populates the Finder paste clipboard; document the separate explicit clipboard workflow if retained.

##### Build, installation and migration

- [x] Preserve the dependency-free SwiftPM/local source-build workflow and package both executables in one Poros.app, using distinct filenames on case-insensitive macOS volumes (e.g. Contents/MacOS/Poros and Contents/MacOS/poros-cli). Expose the CLI as `poros` through a user-owned PATH symlink.
- [ ] Give Poros a distinct, stable bundle identifier and consistent product naming across the package, plist, build script, UI and documentation. Preserve upstream MIT copyright and license; do not inherit or attempt to transfer ClipScylf's privacy grants.
- [ ] Resolve the CLI executable through symlinks, validate its containing bundle and intended identity according to #1, and launch the exact installed app without running-app substitution. Document relinking after relocation, unsupported standalone CLI copies, architecture support and version mismatch recovery.
- [ ] Verify that paired installations and upgrades cannot silently split shelf ownership or restart a running incompatible GUI. Explain that explicit quit clears its in-memory shelf. Test clean-account install, uninstall, moved bundle, symlink discovery, cold and warm starts, simultaneous invocation and old GUI/new CLI combinations.
- [ ] Update README.md, README_ja.md, AGENTS.md, CLAUDE.md and applicable examples/reference documentation so that no default setup recommends clipboard polling, FDA, or bypassing macOS security controls. Explain opt-in clipboard behavior, supported locations/volumes, permission-denial messages, all-items mini drag behavior and session-only storage.
- [ ] Preserve local Apple Development/ad-hoc source builds where supported by #1. Public binary distribution or Homebrew cask publication requires a separate maintainer decision. If approved, require nested code signing, Developer ID/Hardened Runtime, notarization, stapling, entitlement verification and Gatekeeper/offline launch tests on the final distributed artifact; do not ship a self-installer that mutates a signed bundle.

##### Acceptance

- [ ] From a clean supported macOS account, build and install the matched app and CLI, then add a file from a shell and Yazi with the general clipboard unchanged and monitoring disabled.
- [ ] Verify recipient-readable file contents and original names after the CLI exits, including the supported permission and destination matrix from #1. Permission denials are actionable; no false success or FDA fallback.
- [ ] Confirm CLI help/status/list, error reporting, PATH discovery, focus behavior, upgrades and removal using the documented procedures.
- [x] Run `swift build`, `swift test`, `./build.sh` and the relevant integration checks; record OS, signing, supported application versions, observed results and unresolved limitations.
- [ ] Documentation matches the actual shipped behavior. No speculative integrations, background daemon, persistent shelf or automatic clipboard access.

##### References

- [Existing Yazi plugin](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/examples/yazi/system-clipboard.yazi/main.lua)
- [Existing clipboard helper](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/examples/yazi/copy-files-to-pasteboard.swift)
- [Existing build script](https://github.com/curedbylethe/poros/blob/97bc3b4ba5a9ecb04d6052c7f1dad8543ca61022/build.sh)
- [Yazi process argument binding](https://github.com/sxyazi/yazi/blob/d827362816782cba518c6bba9a8c7bec95b8a982/yazi-binding/src/process/command.rs#L144-L157)
- [Helix command expansion](https://github.com/helix-editor/helix/blob/ffcec2edeb996a0169ca50e5d3e707cf1a1fb4b4/book/src/command-line.md#L42-L76)
- [Apple notarization guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

##### Local acceptance evidence (unmerged prototype, 2026-12-13)

Scope of checked items is the local prototype on branch feat/terminal-install at 7b34fd0. Keep this issue open pending #1 and #2.

- [x] macOS 27.0.1 arm64, ad-hoc signing. Swift build, 15 tests, release build, nested signing and strict verification passed. Disposable installation, PATH link, relocation, chained links, collision refusal, explicit upgrade, removal, concurrent cold starts and warm commands passed. A second installation refused the peer. A test GUI with incompatible protocol returned exit 6 twice without restarting.
- [x] Yazi 26.9.1 in a private PTY drove the installed CLI. Verified hover, five unusual filenames, sorted selection, denied and 21-file atomic rejection, conflicting service notification and clear cancellation/confirmation. Recorder verified preserved selection after failure. The general clipboard change count stayed constant during a repeat CLI smoke and Yazi run.
- [x] Bash and Zsh completion probes passed. Helix 25.07.1 command expansion was reviewed. Use constant commands and a companion shell for files.
- [ ] Repeat in a clean account. Verify focus, remote and virtual view rejection, Fish, interactive editor behavior and development signing. Other OS versions remain unverified.
- [ ] Complete #1 and #2, including FDA-off native recipient names and hashes from both surfaces, permission boundaries and same-account trust. Admission is metadata only. No distribution approval.


## Conversation Transcript

_No comments._
