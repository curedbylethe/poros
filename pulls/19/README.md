# Pull Request #19: Audit and reorganize documentation by audience

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5900693701` | Issue ID: `7094374465`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-18T04:22:52Z` | Updated: `2026-12-18T14:13:09Z` | Closed: 2026-12-18T14:13:09Z | Merged at: 2026-12-18T14:13:09Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `546a8253d971c8a198adc54d2bb5c186e304c1cd`
- Head: `curedbylethe:docs/reorganize-documentation` @ `af493f161ac5eae0f78a9d52c28a7ce69d601b82` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary

Stacked on #18 (`feat/yazi-integration-commands`).

- Reorganize documentation around first-time users, integration authors, and contributors with one owning document per topic:
  - `README.md` — prerequisites, Homebrew setup, copyable first-transfer walkthrough, and audience links.
  - `docs/cli-reference.md` — commands, flags, `put` selector syntax, floating panel controls, snapshot limits, and exit-code recovery.
  - `docs/installation.md` — source builds, `./install.sh`, environment variables, upgrades, moving `Poros.app`, uninstall, and exit `5` troubleshooting.
  - `docs/integrations.md` — safe shell pipelines, static completions, Helix caveats, and authoring guidelines for external adapters.
  - `docs/architecture.md` — CLI-owned APFS snapshot staging, shelf lifecycle and GC, Protocol v4 IPC, `SCM_RIGHTS` descriptor transfer, CLI-side `Put.copy`, and same-UID trust boundaries.
  - `docs/contributing.md` — repository layout, design invariants, build/signing steps, CI vs subsystem automated checks, and manual drag/UI checklists.
- Update `README_ja.md`, `examples/yazi/README.md`, `verification/README.md`, `llms.txt`, `AGENTS.md`, and `CLAUDE.md` to match the current Protocol v4 / AppKit-only implementation and fix stale links.

Note: `origin/main` includes PR #17 (`poros put --as-dir`), which is not yet on #18 (`4f32b32`). `--as-dir` is omitted here so every documented flag verifies against this branch's code and should be added after #18 rebases or merges onto `main`.

##### Verification

- `swift test`: 34/34 passed (32 `PorosCoreTests` + 2 `PorosGUITests`).
- Exercised CLI walkthrough against `./build/poros` (`--version`, `--help`, `add --`, `add --stdin0`, `status`, `list`, `put`, `remove`, `clear`, `quit`) in a disposable `/private/tmp` directory.
- Verified 77 relative Markdown links and heading anchors across all 12 documentation files.
- Advisory Vale (`vale --no-global` with Engentic baseline): 0 errors, 0 warnings, and 0 suggestions across 8 English Markdown files.
- Completed a fresh cold-reader review across all three audience paths and resolved all identified gaps.

## Conversation Transcript

### Comment `7842575651` — `curedbylethe` (id `106576103`) (`2026-12-18T14:00:21Z`)

Canonical JSON: [`comments/7842575651.json`](comments/7842575651.json)

##### Plan review

Reviewed head [`8bf996114d676bda2e297d4efe470e244e883329`](https://github.com/curedbylethe/poros/commit/8bf996114d676bda2e297d4efe470e244e883329).
Base `feat/yazi-integration-commands`, merge base [`4f32b320679dd9a814bc37de32968fd148045dbb`](https://github.com/curedbylethe/poros/commit/4f32b320679dd9a814bc37de32968fd148045dbb).
Findings refer to the reviewed head. Fixes land in commits on top of it.

This change organizes the documentation around first-time users, integration authors, and contributors. It adds a first-transfer walkthrough and dedicated reference pages.

**Verdict.** Fix the tutorial cleanup before merging. One blocking finding. [macOS CI](https://github.com/curedbylethe/poros/actions/runs/50224227415) passed for the reviewed head.

##### Claims

| Origin | Claim | Verdict | Evidence |
| --- | --- | --- | --- |
| PR summary | Reorganize documentation around first-time users, integration authors, and contributors with one owning document per topic. | Partly met | The README links the audience guides. The first-transfer cleanup still clears existing user entries. [README.md](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/README.md#L44) · [README.md](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/README.md#L54) |
| PR summary | Update `README_ja.md`, `examples/yazi/README.md`, `verification/README.md`, `llms.txt`, `AGENTS.md`, and `CLAUDE.md` to match the current Protocol v4 / AppKit-only implementation and fix stale links. | Partly met | The named files are updated and 76 relative file targets resolve. The Japanese walkthrough also clears the entire shelf. Heading anchors and the complete advisory prose check were not rerun. [README_ja.md](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/README_ja.md#L44) · [docs/architecture.md](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/docs/architecture.md#L43) |
| Release decision | Merge with the v1.0.2 tag. | Pending release | The installed Homebrew 1.0.1 CLI returned exit `2` for `put`. The release plan resolves the mismatch once the Homebrew formula serves v1.0.2 with Put. |

**Investigated.** Occupied shelf during tutorial cleanup. The implementation retires all entries on clear, including pre-existing entries, and unlinks staged objects on quit.

##### Findings

1. **[blocking] Tutorial cleanup discards existing shelf entries.** If the reader starts with a staged snapshot, the walkthrough’s `poros clear` retires that snapshot along with the sample. `poros quit` then deletes the staged objects. The shell walkthrough also clears the whole shelf after its single-item removal example. Remove only the entries created by the walkthrough by UUID and omit global clear and quit from routine cleanup. Source inspection confirms the effect. The review did not run cleanup against an occupied shelf. [English walkthrough](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/README.md#L44) · [Japanese walkthrough](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/README_ja.md#L44) · [Shell walkthrough](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/docs/integrations.md#L30) · [Shelf clear](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/Sources/PorosCore/Shelf.swift#L252) · [Shutdown cleanup](https://github.com/curedbylethe/poros/blob/8bf996114d676bda2e297d4efe470e244e883329/Sources/PorosCore/Shelf.swift#L221)

**Not checked.** The walkthrough was traced without clearing a live shelf. The v1.0.2 Homebrew install, heading anchors, and advisory prose checks were not independently verified.

&lt;!-- plan-review head=8bf996114d676bda2e297d4efe470e244e883329 --&gt;


## Inline Review Threads

_No inline review comments._
