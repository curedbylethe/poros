# Pull Request #6: Install a matched Poros.app and stage files directly from Yazi

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5805654075` | Issue ID: `6981628979`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-13T14:15:19Z` | Updated: `2026-12-14T23:17:03Z` | Closed: 2026-12-14T23:17:03Z | Merged at: 2026-12-14T23:17:03Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `0a27c171d2038fed9f52885741b921cf3ca7ed54`
- Head: `curedbylethe:feat/terminal-install` @ `ceae08cce7076440fa0f36c6b481193644654870` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Scope
Package the CLI inside Poros.app, sign nested code first and verify the peer executable and bundle. Add explicit local install, upgrade and removal. Replace the clipboard helper with a native Yazi argv adapter. Add static completions and shell and Helix guidance. Keep protocol v2, session state and native drag behavior unchanged.

##### Local verification
macOS 27.0.1 arm64, ad-hoc signing. Swift build, 15 tests, release build, strict signature checks, CLI smoke and disposable installation passed. Tested relocation, link conflicts, cold and warm starts, running upgrade refusal and an incompatible protocol fixture. Local independent review passed after a trailing-newline link regression fix.

Yazi 26.9.1 passed recorder and installed PTY checks including hover, unusual names, denied and over-limit batches, conflicting service and clear confirmation. Clipboard change count stayed constant during repeat smoke and Yazi checks. Bash and Zsh completion probes passed.

##### Remaining gates
Disposable local prototype only. Bundle checks do not authenticate code. No FDA-off native receipt evidence. Clean account, focus, remote and virtual Yazi views, Fish, interactive Helix and development signing remain unverified. No distribution or permission changes.

Related to #3, #1 and #2. Keep all open.


## Conversation Transcript

### Review `6320386954` [COMMENTED] — `curedbylethe` (id `106576103`) (`2026-12-13T14:33:10Z`)

Canonical JSON: [`reviews/6320386954.json`](reviews/6320386954.json) | Commit: 7b34fd09368755b2d9936dc4cdfc6090bd51c48a

##### Plan review

Reviewed head [7b34fd09368755b2d9936dc4cdfc6090bd51c48a](https://github.com/curedbylethe/poros/commit/7b34fd09368755b2d9936dc4cdfc6090bd51c48a)  
Base `main` at merge base [0a27c171d2038fed9f52885741b921cf3ca7ed54](https://github.com/curedbylethe/poros/commit/0a27c171d2038fed9f52885741b921cf3ca7ed54)

The finding is anchored to the reviewed head. Any fix will land as a new commit on top of it.

**What this change does**  
Poros puts the CLI inside the signed GUI bundle. The installer manages the bundle and its PATH link. Yazi sends selected paths as separate CLI arguments.

**Verdict**  
Fix finding 2 before merging. One blocking finding.

| Acceptance criterion | Status | Evidence |
| --- | --- | --- |
| “Run `swift build`, `swift test`, `./build.sh` and relevant integration checks” and record results. Verify local subsets of clean-account installation and admission. Defer receiver and permission gates. | Partly met | The macOS CI job passed build, tests, release packaging, and signature verification. Independent `swift build`, `swift test` (15 tests), and the Yazi recorder test passed. The repository records GUI admission from an existing account. The installer can corrupt the installed pair as described below. [CI run](https://github.com/curedbylethe/poros/actions/runs/49120250902) · [Recorded integration checks](https://github.com/curedbylethe/poros/blob/7b34fd09368755b2d9936dc4cdfc6090bd51c48a/verification/README.md#L56-L66) |

###### Must fix

2. **Overlapping installs remove the successful app** [blocking]. Start two installs against the same empty destination. Pause one after its empty-destination check and let the other finish. When the paused install resumes, its move puts the staged bundle inside the installed bundle. Creating the link then fails. Rollback moves the successful installation into the staging directory and cleanup deletes it. A disposable run reproduced exit 0 from the first install, exit 1 from the second, and a dangling PATH link. Process detection was stubbed to report a stopped app. Mixed installer actions were not tested. Lock the destination before checking it and hold the lock through install, upgrade, or uninstall. Add one overlap regression that asserts the successful app and link survive. [Installer](https://github.com/curedbylethe/poros/blob/7b34fd09368755b2d9936dc4cdfc6090bd51c48a/install.sh#L30-L62)

###### Since the previous review

1. Fixed in 7b34fd0. The exact symlink comparison preserves trailing newlines, and the installer check covers that variant. [Link check](https://github.com/curedbylethe/poros/blob/7b34fd09368755b2d9936dc4cdfc6090bd51c48a/install.sh#L33-L36) · [Regression check](https://github.com/curedbylethe/poros/blob/7b34fd09368755b2d9936dc4cdfc6090bd51c48a/verification/install.zsh#L30-L33)

**Not checked**  
Live GUI admission and real process detection were outside this pass. The independent sequential install check stopped at `poros status` in the review environment. Clean-account setup, remote and virtual Yazi views, Fish, interactive Helix, focus, development signing, and FDA-off recipient reads remain unverified.

&lt;!-- plan-review head=7b34fd09368755b2d9936dc4cdfc6090bd51c48a --&gt;


### Comment `7674605738` — `curedbylethe` (id `106576103`) (`2026-12-13T15:01:59Z`)

Canonical JSON: [`comments/7674605738.json`](comments/7674605738.json)

##### Review response

- Answers review: https://github.com/curedbylethe/poros/pull/6#pullrequestreview-6320386954
- Reviewed head: [7b34fd0](https://github.com/curedbylethe/poros/commit/7b34fd09368755b2d9936dc4cdfc6090bd51c48a)
- New head after this pass: [7b34fd0..ceae08c](https://github.com/curedbylethe/poros/compare/7b34fd09368755b2d9936dc4cdfc6090bd51c48a..ceae08cce7076440fa0f36c6b481193644654870), 1 commit

One finding fixed, one already fixed, none not reproducible, disagreed or deferred. No blocking finding remains open.

| Finding | Status | Change |
| --- | --- | --- |
| 1. Exact symlink comparison preserves trailing newlines | Already fixed in 7b34fd0 | No new change. |
| 2. Overlapping installs remove the successful app [blocking] | Fixed in [ceae08c](https://github.com/curedbylethe/poros/commit/ceae08cce7076440fa0f36c6b481193644654870) | The installer takes an atomic `mkdir` lock on the destination before the occupied check and holds it through install, upgrade and uninstall. An overlapping run now fails before staging and leaves the winner untouched. [Lock](https://github.com/curedbylethe/poros/blob/ceae08cce7076440fa0f36c6b481193644654870/install.sh#L18-L22) · [Regression](https://github.com/curedbylethe/poros/blob/ceae08cce7076440fa0f36c6b481193644654870/verification/install.zsh#L48-L71) |

Verified at ceae08c:

```
swift build
swift test          # 15 tests, 0 failures
./build.sh
zsh verification/install.zsh
```

Live GUI admission, Yazi, Fish, Helix and FDA-off receipts were not re-run; this pass changes only the installer lock and its check.

Ready for re-review at ceae08c.

&lt;!-- review-response to=https://github.com/curedbylethe/poros/pull/6#pullrequestreview-6320386954 head=ceae08cce7076440fa0f36c6b481193644654870 --&gt;


## Inline Review Threads

_No inline review comments._
