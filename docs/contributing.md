# Contributing and verification

Read [Architecture and security model](architecture.md), the [verification record](../verification/README.md), and the [architecture decision record](../verification/decision-record.md) before modifying permissions, spool lifecycle, IPC, or drag behavior.

## Repository layout

| Path | Purpose |
| --- | --- |
| `Sources/poros/main.swift` | CLI argument parsing, pairing checks, AppKit quit/launch, and `add`/`put` entry points. |
| `Sources/poros/Yazi.swift` | `poros integration install yazi` and `poros integration doctor yazi`. |
| `Sources/PorosCore/Spool.swift` | `SpoolPolicy`, `SpoolLayout`, descriptor-relative verification, cloning, fallback copy, and hardening. |
| `Sources/PorosCore/Shelf.swift` | Off-main batch validation, `renameat` admission, `staged`/`active`/`retired` states, pinning, quota, and GC. |
| `Sources/PorosCore/Protocol.swift` | Protocol v4 request/reply models, operand/stdin validation, and `Failure` exit codes. |
| `Sources/PorosCore/Socket.swift` | Private Unix socket `Endpoint` and `Listener`, `4 s` deadlines, `8` workers, and FD transfer hooks. |
| `Sources/PorosCore/Put.swift` | `PutSelection` parsing/resolution and exclusive destination publication (`Put.copy`). |
| `Sources/PorosCore/PorosFormat.swift` | Shelf count and decimal megabyte formatting helpers. |
| `Sources/PorosFD/PorosFD.c` | `SCM_RIGHTS` descriptor send/receive with `FD_CLOEXEC` and padding checks. |
| `Sources/QuickDrop/` | AppKit-only GUI (`main.swift`, `MiniView.swift`, `ManifestView.swift`, `DropIntake.swift`, `Controls.swift`, `Theme.swift`, `ObliqueCutGeometry.swift`). |
| `Tools/generate-assets.swift` | Generates `ObliqueCutGeometry.swift`, `AppIcon.icns`, and `ObliqueCutTemplate*.png` from `Resources/ObliqueCut.svg`. |
| `Tests/PorosCoreTests/` | Unit tests for spool hardening, promise staging, protocol framing, `put`, socket recovery, and asset generation. |
| `Tests/PorosGUITests/` | AppKit rendering, focus-outline, drop-intake, and empty-mini-window tests. |
| `examples/` | Yazi adapter (`examples/yazi/`) and static Bash/Zsh/Fish completions (`examples/completions/`). |
| `verification/` | Smoke, installer, Yazi PTY, and spool benchmark scripts, plus decision and redesign records. |

## Design invariants

- Keep the GUI AppKit-only (`Sources/QuickDrop/` uses no SwiftUI) with zero entitlements, no Full Disk Access, no security-scoped bookmarks, and no App Groups. CLI `poros add` triggers no GUI folder prompts; direct user drops from `Desktop`, `Documents`, or `Downloads` may trigger macOS's per-folder Files & Folders prompt for `Poros.app`.
- Never read, write, or poll the general clipboard (`NSPasteboard.general`), poll the filesystem for source paths, persist staged paths, or stage directories.
- Keep the 20-entry active shelf limit.
- Keep `examples/yazi/poros.yazi` a native `argv` adapter and never modify user configuration files during installation.
- Retain the MIT license from [clip-scylf](https://github.com/hnsol/clip-scylf) in `LICENSE` and bundle it into `Poros.app/Contents/Resources/`.

## Build and test workflow

Quit any running `Poros` process before rebuilding or running verification scripts (`poros quit` or `pkill -x Poros`).

```sh
swift build
swift test
./build.sh
```

`./build.sh` runs `swift Tools/generate-assets.swift`, builds release targets, assembles `build/Poros.app` (including `poros.yazi` and `keymap-snippet.toml`), signs the nested `poros-cli` executable **before** signing `build/Poros.app`, verifies with `codesign --verify --strict --deep build/Poros.app`, and preserves `build/poros` as a symlink to `Poros.app/Contents/MacOS/poros-cli`. Use `CODESIGN_IDENTITY=- ./build.sh` for explicit ad-hoc signing.

## Automated verification suite

Run these checks from the repository root in a graphical macOS session with `Poros` stopped. Every pull request should pass the core CI checks (`swift build`, `swift test`, `./build.sh`, and `codesign --verify --strict --deep build/Poros.app`); run the subsystem scripts whenever changing installation, CLI/IPC/spool behavior, or the Yazi adapter:

| Check | Scope | What it verifies |
| --- | --- | --- |
| `swift test` | Required (CI) | `PorosCoreTests` and `PorosGUITests` unit suite. |
| `CODESIGN_IDENTITY=- ./build.sh && codesign --verify --strict --deep build/Poros.app` | Required (CI) | Release asset generation, ad-hoc bundle signing, and zero-entitlement verification. |
| `zsh verification/install.zsh` | Installer changes | `./install.sh` install, upgrade, uninstall, symlink safety, moved bundle, and overlap-lock checks. |
| `python3 verification/smoke.py` | CLI / IPC / spool changes | End-to-end CLI staging, `list`, `put`, `remove`, `clear`, `SIGTERM`, `quit`, and executable-unlink cleanup. |
| `python3 verification/yazi.py` | Yazi changes (requires `yazi` on `PATH`) | Yazi 26.9.1 PTY recorder tests plus `poros integration install yazi` and `doctor` checks. |
| `python3 verification/yazi.py --live` | Yazi changes (empty shelf) | Live Yazi 26.9.1 PTY `add`/`put`/`show`/`hide`/`clear` against a disposable shelf. |
| `python3 verification/yazi.py --denied` | Yazi changes (empty shelf) | Live Yazi 26.9.1 permission-denied batch rejection. |
| `python3 verification/yazi.py --limit` | Yazi changes (empty shelf) | Live Yazi 26.9.1 >20 entry limit rejection. |
| `python3 verification/yazi.py --unavailable` | Yazi changes | Missing `poros` on `PATH` error handling in Yazi. |
| `python3 verification/benchmark-spool.py` | Spool / GUI performance | Cold/warm latency, GUI/CLI RSS, protected-folder clone SHA-256 parity, and `EXDEV` fallback copy. |

GitHub Actions (`.github/workflows/macos.yml`) runs `swift build`, `swift test`, `CODESIGN_IDENTITY=- ./build.sh`, and `codesign --verify --strict build/Poros.app` on `macos-15-intel`.

## Manual native checks

Automated tests do not verify interactive AppKit drag-and-drop receipt into external applications or live display rendering. See:

- [Manual native verification](../verification/README.md#manual-native-verification) for the `verification/receiver.html`, Finder, Mail draft, `Esc` cancel, and `30 s` delayed-read drag checklist with Full Disk Access off.
- [Unresolved manual GUI checks](../verification/GUI-REDESIGN.md#unresolved--pending-manual-checks) for Retina display capture, VoiceOver speech, and multi-monitor/full-screen checks.

## Prepare a release

Configure these Actions secrets once in the Poros repository. Use separate fine-grained tokens, each with **Contents** and **Pull requests** set to **Read and write** on its target repository.

- `RELEASE_TOKEN` targets `curedbylethe/poros`. It opens the release PR and pushes the approved tag so the tag workflow runs.
- `TAP_TOKEN` targets `curedbylethe/homebrew-tap`. Omit it to skip the formula PR.

Open **Actions > Release Prep > Run workflow** on `main`. Keep the default `patch`, or enter `minor`, `major`, or an exact version such as `1.2.3`. Select `dry_run` to preview without opening a PR. With the GitHub CLI, run these commands from a Poros checkout, reviewing the preview in Actions before the second command.

```sh
gh workflow run release-prep.yml --ref main -f bump_or_version=patch -f dry_run=true
gh workflow run release-prep.yml --ref main -f bump_or_version=patch
```

Review `CFBundleShortVersionString` in `Info.plist` and the generated `CHANGELOG.md` in the `release/vX.Y.Z` PR. Merge after checks pass. The workflow tags the merge commit and tests the tagged build on Intel macOS. GoReleaser publishes the matching changelog section, the Intel app ZIP and `SHA256SUMS`. The app uses ad-hoc signing and has no Apple notarization. Homebrew builds from source at the tagged commit.

If a job fails, fix the cause and choose **Re-run failed jobs** in the original run. If only the tap update fails, retry the Homebrew job and review the formula PR. Never move a published tag.
