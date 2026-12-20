# Pull Request #20: docs: add product demo GIF to README

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5908134242` | Issue ID: `7103207194`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-18T13:40:54Z` | Updated: `2026-12-18T14:13:10Z` | Closed: 2026-12-18T14:13:10Z | Merged at: 2026-12-18T14:13:10Z
- Merge commit SHA: _null_
- Base: `curedbylethe:docs/reorganize-documentation` @ `af493f161ac5eae0f78a9d52c28a7ce69d601b82`
- Head: `curedbylethe:docs/readme-demo-gif` @ `7df59a0beafbd37a6bce79594a20337712b60699` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary

Stacked on #19 (`docs/reorganize-documentation`).

- Add `docs/assets/poros-demo.gif` (`1120x630`, 14.0s loop at 15 fps, 996 KB) recorded live on macOS in the Industrial Night palette, demonstrating selecting files in Yazi 26.9.1, staging with `; y`, revealing the floating Poros mini panel and Transfer Manifest, and dragging a staged file (`oblique-mark.png`) directly into Finder.
- Embed the demo GIF near the top of `README.md` and `README_ja.md`.

##### Verification

- `ffprobe` on `docs/assets/poros-demo.gif`: `1120x630`, `14.000000s`, `210` frames at `15/1` fps, `1,019,984` bytes.
- Visually inspected extracted frames across all four segments (`0.5s`, `2.8s`, `5.2s`, `6.4s`, `7.5s`, `8.7s`, `10.3s`, `11.8s`, `13.4s`) confirming legible typography, real drag preview, Finder drop delivery, and clean framing without menu bar or Dock.
- Verified relative link target `docs/assets/poros-demo.gif` in both `README.md` and `README_ja.md`.

## Conversation Transcript

### Comment `7842578330` — `curedbylethe` (id `106576103`) (`2026-12-18T14:00:28Z`)

Canonical JSON: [`comments/7842578330.json`](comments/7842578330.json)

##### Plan review

Reviewed head [`b11328fed58ba340ef70e567e3d2a1eb720701a1`](https://github.com/curedbylethe/poros/commit/b11328fed58ba340ef70e567e3d2a1eb720701a1).
Base `docs/reorganize-documentation`, merge base [`8bf996114d676bda2e297d4efe470e244e883329`](https://github.com/curedbylethe/poros/commit/8bf996114d676bda2e297d4efe470e244e883329).
Findings refer to the reviewed head. Fixes land in commits on top of it.

This change embeds a short Yazi-to-Finder demo in both READMEs. The animation shows staging, opening the shelf, and dragging a file into Finder.

**Verdict.** Ship after #19’s cleanup fix. Zero blocking findings in this diff. [macOS CI](https://github.com/curedbylethe/poros/actions/runs/50307219205) passed for the reviewed head.

##### Claims

| Origin | Claim | Verdict | Evidence |
| --- | --- | --- | --- |
| PR summary | Add `docs/assets/poros-demo.gif` (`1120x630`, 14.0s loop at 15 fps, 996 KB) recorded live on macOS in the Industrial Night palette, demonstrating selecting files in Yazi 26.9.1, staging with `; y`, revealing the floating Poros mini panel and Transfer Manifest, and dragging a staged file (`oblique-mark.png`) directly into Finder. | Partly met | `ffprobe` measured 1120×630, 210 frames at 15 fps, 14 seconds, and 1,019,984 bytes. Sampled frames show staging, the manifest, a drag preview, and `oblique-mark.png` in Finder. The recording environment and recipient bytes were not independently verified. |
| PR summary | Embed the demo GIF near the top of `README.md` and `README_ja.md`. | Met | Both image references point to the checked-in GIF and include descriptive alt text. [README.md](https://github.com/curedbylethe/poros/blob/b11328fed58ba340ef70e567e3d2a1eb720701a1/README.md#L7) · [README_ja.md](https://github.com/curedbylethe/poros/blob/b11328fed58ba340ef70e567e3d2a1eb720701a1/README_ja.md#L7) |

**Investigated.** Missing asset or incomplete demo sequence. Both Markdown paths resolve at the reviewed head, and extracted frames show the file in Finder.

**Not checked.** The demo was inspected as a rendered asset. Live playback on GitHub and native receipt hashes were not checked.

&lt;!-- plan-review head=b11328fed58ba340ef70e567e3d2a1eb720701a1 --&gt;


## Inline Review Threads

_No inline review comments._
