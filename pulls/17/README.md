# Pull Request #17: Add --as-dir to Poros Put

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5856244901` | Issue ID: `7041754805`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-16T02:00:42Z` | Updated: `2026-12-18T03:36:39Z` | Closed: 2026-12-18T03:36:34Z | Merged at: 2026-12-18T03:36:34Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `ed4f4fde9f7ff51e3b2441d5e5328b651e96704d`
- Head: `curedbylethe:feat/put-as-dir` @ `4fc0d571fbfde2e6c0e984ed2232133d2da8c436` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Goal

Copy selected shelf snapshots into a new named directory with one command.

```sh
poros put 1,3 --as-dir "My Export"
poros put --all --to ~/Downloads --as-dir "My Export"
```

##### What changed

- Add `--as-dir NAME` to `poros put`. The parent defaults to the working directory or comes from `--to DIR`.
- Publish the private staging directory with an exclusive rename after every copy succeeds. Preserve the existing JSON array of copied basenames.
- Validate directory names as single path components and document the flag in both READMEs.

##### Verification

- [x] `swift build` and `swift test` passed.
- [x] `./build.sh` and `zsh verification/install.zsh` passed.
- [x] `python3 verification/smoke.py` passed. Covers selected snapshots, `--all`, both parent modes, existing directories and symlinks, invalid names, and cleanup after collisions.
- [x] `python3 verification/yazi.py` passed.


##### Project Memory

A separate commit adds issue records `0023`–`0032` and refreshes the generated summary. The tracked issue history runs continuously from `0001` through `0032`.


## Conversation Transcript

### Review `6363743455` [COMMENTED] — `curedbylethe` (id `106576103`) (`2026-12-16T02:16:56Z`)

Canonical JSON: [`reviews/6363743455.json`](reviews/6363743455.json) | Commit: 86cee54f58eeaaba322e816711211f13c23c9e8e

##### Plan review

- Reviewed head: [`86cee54f58eeaaba322e816711211f13c23c9e8e`](https://github.com/curedbylethe/poros/commit/86cee54f58eeaaba322e816711211f13c23c9e8e)
- Base branch: `main` (merge-base [`ed4f4fde9f7ff51e3b2441d5e5328b651e96704d`](https://github.com/curedbylethe/poros/commit/ed4f4fde9f7ff51e3b2441d5e5328b651e96704d))

Every finding below is anchored to `86cee54f58eeaaba322e816711211f13c23c9e8e`; fixes should land as new commits on top of it.

**What this change does:** Adds `--as-dir NAME` to `poros put` to copy selected shelf snapshots into a new private subdirectory under `--to DIR` or the working directory and publish it with an exclusive rename after all copies succeed. Also switches `SpoolLayout.isValidFilename` to UTF-8 byte slash checking, updates CLI help and both READMEs, adds smoke/unit checks, and syncs tracked `.projectmem` issue records `0023`–`0032`.

**Verdict:** Fix findings 1, 2, and 3 first (`3 blocking`, `3 non-blocking`).

###### Acceptance criteria

PR #17 links no closing issue, so no formal issue acceptance criteria exist. Verification against the PR's stated changes:

| PR statement | Status | Evidence |
| --- | --- | --- |
| Add `--as-dir NAME` to `poros put`. The parent defaults to the working directory or comes from `--to DIR`. | Partly met | [`Sources/poros/main.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/poros/main.swift#L100-L118), [`Sources/PorosCore/Put.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Put.swift#L79-L176); `python3 verification/smoke.py` passed at `86cee54`. See findings 2, 3, and 4. |
| Publish the private staging directory with an exclusive rename after every copy succeeds. Preserve the existing JSON array of copied basenames. | Partly met | [`Sources/PorosCore/Put.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Put.swift#L116-L166), [`Sources/poros/main.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/poros/main.swift#L177); `swift test` (`PorosTests.testPutHoldsSelectedSnapshotsAcrossShelfCleanup`) and `python3 verification/smoke.py` passed at `86cee54`. Skips pre-copy existence check for `--as-dir` (finding 1). |
| Validate directory names as single path components and document the flag in both READMEs. | Partly met | [`Sources/PorosCore/Spool.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Spool.swift#L82-L89), [`README.md`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/README.md#L63-L70), [`README_ja.md`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/README_ja.md#L68); `python3 verification/smoke.py` passed at `86cee54`. `poros --help` omits the single-name rule and stderr gives only a generic usage error (finding 3); shell completions omit `--as-dir` (finding 6). |

###### Findings

1. **`--as-dir` skips pre-copy existence check and copies up to 1 GiB before failing** `[blocking]` — [`Sources/PorosCore/Put.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Put.swift#L103-L114), [`Sources/PorosCore/Put.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Put.swift#L158-L166)
   - **Affected behavior:** Line 109 (`guard directoryName == nil else { continue }`) skips the pre-copy existence check without checking `directoryName` via `fstatat`. When `--as-dir` targets an existing directory, file, symlink, or case-insensitive match, `Put.copy` creates `.poros-put-&lt;UUID&gt;`, opens every file, and copies the whole batch (up to the 1 GiB quota) before `renameatx_np` hits `EEXIST` and deletes everything. Under low free space it fails mid-copy with `Cannot copy snapshot.` instead of `Destination already exists.`. When the target already exists inside a mode-`0500` `--to` directory, `poros put 1 --to &lt;ro&gt; --as-dir AlreadyHere` fails at `mkdirat` with `Cannot prepare files in destination directory.` (exit 4) instead of rejecting the existing destination first.
   - **Smallest viable fix:** Before `mkdirat`, if `let directoryName`, call `fstatat(dir, directoryName, &info, AT_SYMLINK_NOFOLLOW)`: throw `error("Destination already exists.", name: directoryName, errno: EEXIST)` on `0`, and `error("Cannot check destination.", name: directoryName)` when `errno != ENOENT`. Keep `renameatx_np(..., RENAME_EXCL)` for concurrent races.
   - **Verification limits:** Did not simulate `ENOSPC`; reproduced existing-directory and read-only-parent behavior with `./build/poros`.

2. **Destination `--to` and filesystem errors drop the OS failure reason** `[blocking]` — [`Sources/PorosCore/Put.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Put.swift#L85-L96), [`Sources/PorosCore/Put.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/PorosCore/Put.swift#L117-L119)
   - **Affected behavior:** `error(_:name:errno:)` maps `errno` to an exit code and drops the reason from the message. Passing a non-existent `--to` directory (`ENOENT`, with or without `--as-dir`), a regular file (`ENOTDIR`), a dangling symlink (`ENOENT`), or a mode-`0000` directory (`EACCES`) all print `poros: put: Cannot open destination directory. "&lt;path&gt;"`. A mode-`0500` `--to` directory prints `Cannot prepare files in destination directory. "&lt;path&gt;"` without saying permission was denied, and `Cannot copy snapshot.` / `Cannot prepare destination file.` / `Cannot publish destination directory.` drop `ENOSPC`/`EROFS`/`ENAMETOOLONG` reasons.
   - **Smallest viable fix:** Return distinct messages for `open(directory, ...)` (`ENOENT`: `"Destination directory does not exist."`, `ENOTDIR`: `"Destination is not a directory."`, `EACCES`/`EPERM`: `"Permission denied for destination directory."`) and append `String(cString: strerror(value))` in `error(...)` for generic filesystem errors.
   - **Verification limits:** Did not test `ENOSPC` or `EROFS` mounts; verified `ENOENT`, `ENOTDIR`, dangling symlink, mode `0500`, and mode `0000` against `./build/poros`.

3. **Invalid `--as-dir` / `--to` arguments give an opaque usage error and `--help` omits the single-name rule** `[blocking]` — [`Sources/poros/main.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/poros/main.swift#L8-L11), [`Sources/poros/main.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/poros/main.swift#L106-L113)
   - **Affected behavior:** Passing `--as-dir "a/b"`, `--as-dir ""`, `--as-dir "."`, `--as-dir ".."`, a &gt;255-byte name, missing `--as-dir` value, or duplicate `--as-dir` prints only `poros: put: Invalid arguments. See poros --help.` (exit 2). Running `poros --help` prints `Use --as-dir NAME to copy into a new subdirectory.` without stating that `NAME` must be a single directory name without `/`, `.`, or `..`.
   - **Smallest viable fix:** Throw specific `PutError(code: .usage, ...)` messages in `putArguments` (missing value, duplicate flag, or invalid single directory name) and update `usage` line 11 to state the single-name rule with matching 4-space indentation.
   - **Verification limits:** Verified all invalid `--as-dir` cases and `--help` output against `./build/poros`.

4. **`--as-dir` silently consumes a following flag (`--to` / `--all`) as a literal directory name** `[non-blocking]` — [`Sources/poros/main.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Sources/poros/main.swift#L109-L113)
   - **Affected behavior:** `poros put 1 --as-dir --to` exits `0`, prints `["a.txt"]`, and creates a directory literally named `--to` in the working directory. `poros put 1 --to &lt;dir&gt; --as-dir --all` likewise creates a directory literally named `--all` containing only item 1.
   - **Smallest viable fix:** Reject known `put` option tokens (`--to`, `--as-dir`, `--all`) as bare values for `--as-dir` (and `--to`) with a usage error.
   - **Verification limits:** Verified `--as-dir --to` against `./build/poros`; `--as-dir --all` verified by code inspection.

5. **CI `swift test` lacks regression coverage for `--as-dir` ACLs, quarantine, errors, cleanup, and UTF-8 combining-slash rejection** `[non-blocking]` — [`Tests/PorosCoreTests/PorosTests.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Tests/PorosCoreTests/PorosTests.swift#L100-L120), [`Tests/PorosCoreTests/SpoolTests.swift`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/Tests/PorosCoreTests/SpoolTests.swift#L164-L170), [`verification/smoke.py`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/verification/smoke.py#L91-L112)
   - **Affected behavior:** CI runs `swift test`, not `verification/smoke.py`. `testPutHoldsSelectedSnapshotsAcrossShelfCleanup` checks only file contents under `Group/`; it does not assert mode `0o700`/no inherited ACL on `Group` or `Group/&lt;name&gt;`, quarantine preservation inside `Group/`, `Put.copy(..., asDirectory:)` error/cleanup paths, or `SpoolLayout.isValidFilename("../\u{0301}name")`. `verification/smoke.py` does not test a non-existent `--to` directory or assert stderr messages.
   - **Smallest viable fix:** Add `Group` ACL/mode/quarantine and `Put.copy` error/cleanup assertions in `PorosTests`, add `"../\u{0301}name"` to `SpoolTests.testIPCInjectionAndSpoolBoundaryEscapes`, and assert decisive stderr messages (including missing `--to`) in `verification/smoke.py`.
   - **Verification limits:** Verified by inspecting all test files, `.github/workflows/macos.yml`, and running `swift test` (34/34 passed).

6. **Static shell completions omit `--as-dir`** `[non-blocking]` — [`examples/completions/poros.bash`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/examples/completions/poros.bash#L9), [`examples/completions/_poros`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/examples/completions/_poros#L10-L11), [`examples/completions/poros.fish`](https://github.com/curedbylethe/poros/blob/86cee54f58eeaaba322e816711211f13c23c9e8e/examples/completions/poros.fish#L5-L6)
   - **Affected behavior:** None of the three bundled completion scripts include `--as-dir`, and Zsh `_poros` offers `--all --to` as the value right after `--as-dir`.
   - **Smallest viable fix:** Add `--as-dir` to all three scripts and avoid suggesting flags as the `--as-dir` argument in `_poros`.
   - **Verification limits:** Verified by reading all three completion scripts; did not run interactive shell completion.

**Success output note:** On success, `poros put ... --as-dir NAME` prints the JSON basename array (`["a.txt","b.txt"]`) on stdout with empty stderr, matching the documented `put` contract. It does not echo the created directory name or destination path.

Not checked: `EROFS`/`ENOSPC` and non-APFS destinations, live concurrent `renameatx_np` race during `--as-dir` publication, `examples/completions/poros.fish` syntax, and interactive Appendix B native drag receipt.

&lt;!-- plan-review head=86cee54f58eeaaba322e816711211f13c23c9e8e --&gt;


### Comment `7757128435` — `curedbylethe` (id `106576103`) (`2026-12-16T02:35:41Z`)

Canonical JSON: [`comments/7757128435.json`](comments/7757128435.json)

##### Review response

[Review](https://github.com/curedbylethe/poros/pull/17#pullrequestreview-6363743455)

Reviewed head [`86cee54f58eeaaba322e816711211f13c23c9e8e`](https://github.com/curedbylethe/poros/commit/86cee54f58eeaaba322e816711211f13c23c9e8e)

New head [`4fc0d571fbfde2e6c0e984ed2232133d2da8c436`](https://github.com/curedbylethe/poros/commit/4fc0d571fbfde2e6c0e984ed2232133d2da8c436)

`86cee54..4fc0d57` adds three commits.

Fixed all six findings. No blocking findings remain from this review.

1. **Grouped destination preflight** — [`7a927c0`](https://github.com/curedbylethe/poros/commit/7a927c098069540394a3b1db4c4c8f36e42962da) checks availability before staging. The final exclusive rename still protects against races. [Put.swift](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/Sources/PorosCore/Put.swift#L111)
2. **Filesystem diagnostics** — [`7a927c0`](https://github.com/curedbylethe/poros/commit/7a927c098069540394a3b1db4c4c8f36e42962da) reports the OS error while preserving the existing exit codes. [Put.swift](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/Sources/PorosCore/Put.swift#L96)
3. **Option diagnostics and help** — [`7a927c0`](https://github.com/curedbylethe/poros/commit/7a927c098069540394a3b1db4c4c8f36e42962da) reports missing, duplicate, and invalid values and documents the single directory name requirement. [main.swift](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/Sources/poros/main.swift#L11)
4. **Options consumed as values** — [`7a927c0`](https://github.com/curedbylethe/poros/commit/7a927c098069540394a3b1db4c4c8f36e42962da) rejects known Put options as values for `--as-dir` and `--to`. [main.swift](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/Sources/poros/main.swift#L114)
5. **Regression coverage** — [`7a927c0`](https://github.com/curedbylethe/poros/commit/7a927c098069540394a3b1db4c4c8f36e42962da) tests grouped permissions, ACLs, quarantine, preflight and cleanup in Swift, and checks diagnostics in CLI smoke. [PorosTests.swift](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/Tests/PorosCoreTests/PorosTests.swift#L115) · [SpoolTests.swift](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/Tests/PorosCoreTests/SpoolTests.swift#L165) · [smoke.py](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/verification/smoke.py#L93)
6. **Shell completions** — [`04252a3`](https://github.com/curedbylethe/poros/commit/04252a3a883541a9d4b543802487b4e5b8453554) adds the flag in Bash, Zsh, and Fish. [poros.bash](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/examples/completions/poros.bash#L8) · [_poros](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/examples/completions/_poros#L14) · [poros.fish](https://github.com/curedbylethe/poros/blob/4fc0d571fbfde2e6c0e984ed2232133d2da8c436/examples/completions/poros.fish#L7)

Verified at `4fc0d57` with `swift build`, `swift test`, `./build.sh`, `zsh verification/install.zsh`, `python3 verification/smoke.py`, and `python3 verification/yazi.py`. Bash and Zsh also passed syntax and targeted completion checks. Fish was unavailable. Disk-full and read-only mounts were not simulated.

Ready for re-review at `4fc0d57`.

&lt;!-- review-response to=https://github.com/curedbylethe/poros/pull/17#pullrequestreview-6363743455 head=4fc0d571fbfde2e6c0e984ed2232133d2da8c436 --&gt;


## Inline Review Threads

_No inline review comments._
