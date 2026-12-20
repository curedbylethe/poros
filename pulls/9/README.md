# Pull Request #9: Redesign Poros GUI with Oblique Cut identity

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Pull Request ID: `5843669459` | Issue ID: `7026897289`
- State: `closed` | Draft: `false`
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T12:54:29Z` | Updated: `2026-12-15T14:15:29Z` | Closed: 2026-12-15T14:15:29Z | Merged at: 2026-12-15T14:15:29Z
- Merge commit SHA: _null_
- Base: `curedbylethe:main` @ `1844e45fd0c4b2e65991defd91d3a5738192c5fe`
- Head: `curedbylethe:feat/gui-redesign` @ `62c96c907a0027f863b4c3c3f9cbf769192e906e` (repo: `curedbylethe/poros` (id `1486028308`))
- Labels: _none_
- Milestone: _null_
- Patch: _not captured_

## Body

##### Summary

Redesigns the Poros GUI around the Oblique Cut identity and interface specification, using native AppKit views with no new dependencies.

- Refines the editable 280 x 280 vector master `Resources/ObliqueCut.svg` and generates native CoreGraphics geometry, the app icon, and the menu-bar template at build time. No runtime SVG or web renderer is used.
- Replaces the SwiftUI tray and mini window with a 235 pt mini handle and 320 pt transfer manifest using light and dark palettes, 20 capacity segments, stable-ID selection, row remove and CLEAR actions, accessible controls, visible focus, and copy-only drag for all items or selected rows.
- Preserves PorosCore, Protocol v3, the CLI, snapshot lifecycle, drag pinning and retention, same-UID boundaries, panel visibility behavior, and menu actions.
- Documents deviations and pending manual checks in `verification/GUI-REDESIGN.md`.

##### Verification

- `swift build`, `swift test` (25/25), `CODESIGN_IDENTITY=- ./build.sh`, and `codesign --verify --strict --deep build/Poros.app` pass.
- `zsh verification/install.zsh`, `python3 verification/smoke.py`, and `python3 verification/yazi.py` with default, `--live`, `--denied`, and `--limit` pass.
- `python3 verification/benchmark-spool.py` passes: idle GUI RSS 62,240 KB versus 64,256 KB baseline; cold start median 252.043 ms versus 319.495 ms; warm 100 MiB median 18.879 ms versus 19.501 ms.
- Independent review found two blocking accessibility and focus issues plus five non-blocking fixes. All were fixed in `76517f9` and re-review returned Ship with 0 blocking findings. Two non-blocking follow-ups remain: GUI test coverage and pre-existing Japanese menu strings.

##### Known limits

- Manual drag receipt, cancellation, and delayed reads (Appendix B), real VoiceOver speech, multi-monitor and full-screen behavior, display screenshots at 1x and Retina, and independent Chinese-reader legibility validation remain pending.
- Same-UID processes remain unauthenticated under ad-hoc signing; directory staging and unsupported volumes remain rejected as before.


## Conversation Transcript

### Review `6351680651` [COMMENTED] — `curedbylethe` (id `106576103`) (`2026-12-15T13:09:47Z`)

Canonical JSON: [`reviews/6351680651.json`](reviews/6351680651.json) | Commit: faa46274f950ca7bc6696f93e5d67f5578382adc

##### Plan review

Reviewed head [faa46274f950ca7bc6696f93e5d67f5578382adc](https://github.com/curedbylethe/poros/commit/faa46274f950ca7bc6696f93e5d67f5578382adc)  
Base `main` at merge base [1844e45fd0c4b2e65991defd91d3a5738192c5fe](https://github.com/curedbylethe/poros/commit/1844e45fd0c4b2e65991defd91d3a5738192c5fe)

All findings refer to the reviewed head. Fixes can land as new commits on top of it.

This PR replaces the SwiftUI shelf with a native AppKit mini handle and transfer manifest. It generates the Oblique Cut geometry, app icon and menu-bar template from an editable SVG.

Fix findings 1–4 before merge. **4 blocking findings.**

###### Acceptance criteria

| Criterion | Status | Evidence |
|---|---|---|
| Both chosen appearances reproduce the reference geometry and structural hierarchy; compare native screenshots at normal and Retina scale. Check one, three and twenty items; long/Unicode/duplicate names; no selection; multi-selection; empty and disabled states. | Partly met | The implementation uses the specified dimensions and documents offscreen renders. Actual display comparisons and a separate one-item capture remain pending. [Render record](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/verification/GUI-REDESIGN.md#L77-L88) |
| Validate logo shape with a reader familiar with Chinese characters, check 16, 20, 32 and 128 pt, and retain the editable SVG master. The supplied drawing is a starting point; do not use a raster crop or substitute an ordinary font glyph. | Partly met | The SVG and build generator are present. Independent reader validation and actual-size review remain unverified. [SVG master](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Resources/ObliqueCut.svg#L1-L12) · [Manual checks](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/verification/GUI-REDESIGN.md#L82-L88) |
| Check add/show/hide, selection, remove/clear, mini drag-all and expanded drag-selected, cancellation, delayed reads, multi-display/fullscreen and focus behavior. Preserve copy-only drag and retention lifecycle. Reconcile the repository's remaining Appendix B evidence with actual manual results; don't claim unperformed tests. | Unmet | Findings 1–4 cover broken or incomplete interaction. The shelf pinning implementation is unchanged. External drop receipt, Esc cancellation, delayed reads and display behavior remain pending. [Manual checks](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/verification/GUI-REDESIGN.md#L82-L88) |
| Run existing Swift tests, build/sign, install, CLI smoke and Yazi checks. Record before/after idle GUI RSS, cold startup and warm staging using the same benchmark setup. Latest PR reports 62.5 MiB idle GUI RSS, 311.8 ms cold, 23.2 ms warm 100 MiB; avoid material regressions, aim toward lower RSS without changing architecture. These are baselines, not guaranteed targets. | Met | All 29 Swift tests passed. The debug build, ad-hoc package build and strict deep signature verification passed. Install, smoke, Yazi and benchmark results are recorded at this head and were not independently rerun. [Verification record](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/verification/GUI-REDESIGN.md#L54-L74) |
| Keep same-UID trust limitations and unsupported directory staging explicit. Public distribution and unrelated architecture changes are outside this redesign. | Met | Protocol, spool, socket, CLI, installer and Yazi adapter are unchanged. The existing trust and regular-file scope remain documented. [Scope and trust](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/README.md#L5-L15) |

###### Must fix

1. **Mini handle cannot drag staged files** [blocking]

   Stage one file and drag the active mini body. The view receives the items but never receives its Shelf. The drag handler exits at the nil Shelf guard before it creates a drag session or pins the files. Pass the existing Shelf to MiniRootView at construction or configuration and assign it to MiniDragView. Verified the setup path and guard in source. External receipt remains pending. [Mini setup](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/main.swift#L130-L135) · [Mini configuration](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/MiniView.swift#L31-L68) · [Drag guard](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L379-L404)

2. **Removing an earlier row discards a surviving selection** [blocking]

   Stage A, B and C, select C, then remove A with its row button. With the selection at old index 2, reloadData emits a synchronous selection-change notification with zero selected rows. That empties selectedIDs before the restore, leaving C on the shelf with its selection lost and the transfer button disabled. Capture the retained IDs before reloading and use that snapshot to restore rows and synchronize selectedIDs. An offscreen AppKit probe reproduced the notification and empty restore. The full mouse sequence was not exercised. [Reload and restore](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/ManifestView.swift#L355-L370) · [Selection delegate](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/ManifestView.swift#L730-L735)

3. **Keyboard focus disappears in the manifest table with no selection** [blocking]

   Open a populated manifest with no rows selected and Tab from Collapse to the table. The table accepts focus with zero selected rows, the native focus ring is disabled, and custom outlines require a selected row. Restore a native ring or draw an outline around the viewport when the focused table has no selection. An offscreen AppKit probe confirmed the focus state. Contrast on a physical display and VoiceOver speech were not checked. [Focus settings and Tab order](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/ManifestView.swift#L321-L345) · [Outline condition](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/ManifestView.swift#L446-L457)

4. **Footer drag preview starts at an offset from the pointer** [blocking]

   With the manifest away from the screen origin, select a row and drag from the footer. AppKit requires initial frames in the initiating view's coordinates. The shared helper supplies screen coordinates, so AppKit applies the view offset to an already absolute position. The preview can start offscreen. Convert the event from window to view coordinates and place the preview below the pointer in the flipped view. This also corrects the mini preview once finding 1 is fixed. Verified the AppKit API contract and both callers. Live preview rendering was not exercised. [Frame calculation](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L10-L44) · [Footer call](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L269-L289)

###### Should fix

5. **The asset generator silently misreads relative SVG commands** [non-blocking]

   Replacing `L83.5 35` with the equivalent `l39 0` produces vertex `(39, 0)` instead of `(83.5, 35)` and still passes the four-path, seven-subpath input. The regex drops the command letter before parsing. Tokenize command letters and reject unsupported commands before reading coordinates. Add this case to the malformed-master test. The parser reproduced the bad vertex. The checked-in master uses supported commands. [Parser](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Tools/generate-assets.swift#L16-L71)

6. **Appendix B names a removed drag control** [non-blocking]

   Step 3 asks testers to drag the mini panel's `All N` control. The redesign shows the count and staged size on the panel body. Update the step to say where to start the drag. Verified against the render code. [Appendix B](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/verification/README.md#L50) · [Mini drawing](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/MiniView.swift#L77-L111)

###### Since the previous review

The PR summary records the earlier review and its follow-up. Earlier finding numbers are listed here.

- 1. Fixed in 76517f9. The controls and mini body implement accessibility press. [Control press](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L108-L112) · [Mini press](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L355-L359)
- 2. Fixed in 76517f9. The selected transfer control strokes its focus outline in the background color. The table focus case in this review is separate. [Transfer outline](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L249-L256)
- 3. Fixed in 76517f9. Resource lookup uses the bundle image and the build copies both template scales. Actual Retina display output remains pending. [Template lookup](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/main.swift#L141-L145) · [Resource copy](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/build.sh#L20-L22)
- 4. Fixed in 76517f9. The button ignores repeated Enter and Space events. [Key handler](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L99-L105)
- 5. Addressed in faa4627 for the formatting and malformed-master scope. Four new tests pass. AppKit interaction is outside those tests. [Formatting tests](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Tests/PorosCoreTests/FormattingTests.swift#L3-L25) · [Generator test](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Tests/PorosCoreTests/DesignAssetsTests.swift#L3-L44)
- 6. Fixed in 76517f9. Mini expand checks release bounds. [Mouse release](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L407-L417)
- 7. Fixed in faa4627. Status and context menu labels are in English. [Status menu](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/main.swift#L154-L165) · [Context menu label](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/ManifestView.swift#L711-L719)
- 8. Fixed in 76517f9. The shortcut handlers check for Command as they did before the redesign. [Full panel shortcuts](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/main.swift#L35-L51) · [Mini shortcut](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/main.swift#L77-L82)
- 9. Fixed in 76517f9. The drag views remove unused hover state. [Mini drag state](https://github.com/curedbylethe/poros/blob/faa46274f950ca7bc6696f93e5d67f5578382adc/Sources/QuickDrop/Controls.swift#L328-L343)

###### Verification limits

Native drop receipt, Esc cancellation, delayed reads, VoiceOver speech, physical display comparisons, multi-display and full-screen interaction, independent glyph legibility, and the reported transient CoreText exception were not independently verified. Install, smoke, Yazi and benchmarks were reviewed from the recorded evidence.

&lt;!-- plan-review head=faa46274f950ca7bc6696f93e5d67f5578382adc --&gt;


### Comment `7736427502` — `curedbylethe` (id `106576103`) (`2026-12-15T13:23:21Z`)

Canonical JSON: [`comments/7736427502.json`](comments/7736427502.json)

##### Review response

- Review: [PR #9 plan review](https://github.com/curedbylethe/poros/pull/9#pullrequestreview-6351680651)
- Reviewed head: [faa46274f950ca7bc6696f93e5d67f5578382adc](https://github.com/curedbylethe/poros/commit/faa46274f950ca7bc6696f93e5d67f5578382adc)
- New head: [d20ecc4a13af3f24c604ad6eaa89e9539047f84d](https://github.com/curedbylethe/poros/commit/d20ecc4a13af3f24c604ad6eaa89e9539047f84d), `faa46274f950ca7bc6696f93e5d67f5578382adc..d20ecc4a13af3f24c604ad6eaa89e9539047f84d` (7 commits)

Outcome: 6 findings fixed, 0 already fixed, 0 not reproducible, 0 disagreed, 0 deferred; no blocking findings remain open.

| Finding | Status | Change |
|---|---|---|
| 1. Mini handle cannot drag staged files | Fixed in [4381f92](https://github.com/curedbylethe/poros/commit/4381f9290193ca63e374eca52c3ecd07c620729c) | `MiniRootView.configure(shelf:)` assigns the existing shelf to `MiniDragView`, and `main.swift` configures the mini view with it. [MiniView.swift](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/MiniView.swift#L57-L59) |
| 2. Removing an earlier row discards a surviving selection | Fixed in [0de483a](https://github.com/curedbylethe/poros/commit/0de483a9f0aa90c6f805a08e598f81e1c14f2740) | `update(items:)` snapshots retained IDs before `reloadData`, restores rows from that snapshot, and resynchronizes `selectedIDs` after reload. [ManifestView.swift](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/ManifestView.swift#L358-L366) |
| 3. Keyboard focus disappears in the manifest table with no selection | Fixed in [7587d4e](https://github.com/curedbylethe/poros/commit/7587d4e79418bbc2965118c98dbd50887a123961) | `ManifestRootView` draws a 2 px focus outline around the table viewport when the table is keyboard-focused with no selection, and redraws on focus changes. [ManifestView.swift](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/ManifestView.swift#L595-L602) |
| 4. Footer drag preview starts at an offset from the pointer | Fixed in [af7152e](https://github.com/curedbylethe/poros/commit/af7152ec8b79fc480dbc985eb21484f2e7a26738) | `makeStagedDraggingItems` converts the event location into the source view's flipped coordinates and places the preview below the pointer. [Controls.swift](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/Controls.swift#L15-L43) |
| 5. The asset generator silently misreads relative SVG commands | Fixed in [4e1eb3e](https://github.com/curedbylethe/poros/commit/4e1eb3e8937ce62d31c13220d3ab1b912217a59e) | The tokenizer now captures all ASCII command letters so unsupported commands fail explicitly, and the malformed-master tests cover a relative `l` command. [generate-assets.swift](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Tools/generate-assets.swift#L18) · [DesignAssetsTests.swift](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Tests/PorosCoreTests/DesignAssetsTests.swift#L51) |
| 6. Appendix B names a removed drag control | Fixed in [50ce4d6](https://github.com/curedbylethe/poros/commit/50ce4d6f410f5423c11a5470c80a9b6c8625691a) | Step 3 now directs testers to drag from the mini panel body (the count and staged-size surface). [verification/README.md](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/verification/README.md#L50) |

Verified at d20ecc4:

```sh
swift build
swift test
CODESIGN_IDENTITY=- ./build.sh
codesign --verify --strict --deep build/Poros.app
zsh verification/install.zsh
python3 verification/smoke.py
```

All passed (`swift test`: 30/30). Not rerun: `python3 verification/yazi.py*`, `python3 verification/benchmark-spool.py`, and interactive manual checks (drag receipt, live preview, VoiceOver, physical-display focus contrast).

Ready for re-review at `d20ecc4`.

&lt;!-- review-response to=https://github.com/curedbylethe/poros/pull/9#pullrequestreview-6351680651 head=d20ecc4a13af3f24c604ad6eaa89e9539047f84d --&gt;


### Review `6352402720` [COMMENTED] — `curedbylethe` (id `106576103`) (`2026-12-15T13:52:05Z`)

Canonical JSON: [`reviews/6352402720.json`](reviews/6352402720.json) | Commit: d20ecc4a13af3f24c604ad6eaa89e9539047f84d

##### Plan review

Reviewed head [d20ecc4a13af3f24c604ad6eaa89e9539047f84d](https://github.com/curedbylethe/poros/commit/d20ecc4a13af3f24c604ad6eaa89e9539047f84d)  
Base `main` at [1844e45fd0c4b2e65991defd91d3a5738192c5fe](https://github.com/curedbylethe/poros/commit/1844e45fd0c4b2e65991defd91d3a5738192c5fe)

All findings refer to this head. Fixes can land as new commits on top of it.

PR #9 replaces the SwiftUI shelf with native AppKit views and generates the Oblique Cut assets. The follow-up connects the mini drag view to the shelf, restores selection by ID, and updates drag previews, SVG validation and the verification guide.

Fix finding 3 before merge. **1 blocking finding.**

###### Acceptance criteria

| Criterion | Status | Evidence |
|---|---|---|
| Both chosen appearances reproduce the reference geometry and structural hierarchy; compare native screenshots at normal and Retina scale. Check one, three and twenty items; long/Unicode/duplicate names; no selection; multi-selection; empty and disabled states. | Partly met | The implementation uses the specified dimensions and documents offscreen renders. Actual display comparisons and a separate one-item capture remain pending. [Render record](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/verification/GUI-REDESIGN.md#L77-L88) |
| Validate logo shape with a reader familiar with Chinese characters, check 16, 20, 32 and 128 pt, and retain the editable SVG master. The supplied drawing is a starting point; do not use a raster crop or substitute an ordinary font glyph. | Partly met | The SVG and build generator are present. Independent reader validation and actual-size review remain unverified. [SVG master](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Resources/ObliqueCut.svg#L1-L12) · [Manual checks](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/verification/GUI-REDESIGN.md#L82-L88) |
| Check add/show/hide, selection, remove/clear, mini drag-all and expanded drag-selected, cancellation, delayed reads, multi-display/fullscreen and focus behavior. Preserve copy-only drag and retention lifecycle. Reconcile the repository's remaining Appendix B evidence with actual manual results; don't claim unperformed tests. | Unmet | The AppKit probe confirmed selection survives row removal. The empty-selection keyboard focus outline is still invisible (finding 3). External drop receipt, cancellation, delayed reads and display behavior remain pending. [Manual checks](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/verification/GUI-REDESIGN.md#L82-L88) |
| Run existing Swift tests, build/sign, install, CLI smoke and Yazi checks. Record before/after idle GUI RSS, cold startup and warm staging using the same benchmark setup. Latest PR reports 62.5 MiB idle GUI RSS, 311.8 ms cold, 23.2 ms warm 100 MiB; avoid material regressions, aim toward lower RSS without changing architecture. These are baselines, not guaranteed targets. | Met | All 30 Swift tests passed. The debug build, ad-hoc package build and strict deep signature verification passed. The implementer reports install and smoke passes at this head. Yazi and performance results come from the earlier recorded run. [Verification record](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/verification/GUI-REDESIGN.md#L54-L74) |
| Keep same-UID trust limitations and unsupported directory staging explicit. Public distribution and unrelated architecture changes are outside this redesign. | Met | Protocol, spool, socket, CLI, installer and Yazi adapter are unchanged. The existing trust and regular-file scope remain documented. [Scope and trust](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/README.md#L5-L15) |

###### Must fix

3. **The no-selection keyboard focus outline is still invisible** [blocking]

   Open a populated manifest with no selection and Tab from Collapse to the table. The native focus ring is disabled. The replacement draws inside the scroll viewport from the parent view, beneath the list. An offscreen probe of the real manifest on macOS 27.0.1 confirmed the table became first responder with zero selected rows and that the outline branch ran. The focused and unfocused 320 × 340 renders differed by **0 pixels**. Drawing the top and bottom strokes outside the viewport in a temporary probe made **948 pixels** change. Move the outline outside the viewport, or draw it in a view above the scrolling content. Add a focused versus unfocused render check in this state. Physical display and VoiceOver checks remain pending. [Native focus configuration](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/ManifestView.swift#L321-L324) · [Outline drawing](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/ManifestView.swift#L595-L600)

###### Since the previous review

- 1. Fixed in `4381f92`. The app passes the live shelf to the mini before it presents the panel, so the drag guard can reach validation and pinning. Verified through the setup and drag paths. Live receipt remains pending. [Setup](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/main.swift#L130-L136) · [Mini wiring](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/MiniView.swift#L57-L59) · [Pinning and drag start](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/Controls.swift#L377-L397)
- 2. Fixed in `0de483a`. The manifest snapshots retained IDs before reloading. With actual staged A, B and C, selecting C then removing A kept C selected in the offscreen manifest. [Selection restoration](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/ManifestView.swift#L355-L372)
- 3. Still open after `7587d4e`. The new drawing runs behind the list. See finding 3.
- 4. Fixed in `af7152e`. Both custom sources now use frames in their flipped source view, as required by AppKit. Live preview rendering remains pending. [Frame calculation](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/Controls.swift#L10-L34) · [Footer call](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/Controls.swift#L278-L282) · [Mini call](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Sources/QuickDrop/Controls.swift#L393-L397)
- 5. Fixed in `4e1eb3e` for the reported relative line. `testGeneratorRejectsRelativeObliqueCutCommand` passes and checks the explicit diagnostic. Packaging generates the committed master successfully. [Regression test](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/Tests/PorosCoreTests/DesignAssetsTests.swift#L51-L63)
- 6. Fixed in `50ce4d6`. Appendix B now directs testers to the mini panel body. [Appendix B](https://github.com/curedbylethe/poros/blob/d20ecc4a13af3f24c604ad6eaa89e9539047f84d/verification/README.md#L48-L51)

[Previous review](https://github.com/curedbylethe/poros/pull/9#pullrequestreview-6351680651)

[Implementer verification](https://github.com/curedbylethe/poros/pull/9#issuecomment-7736427502)

###### Verification

`swift test` passed 30/30. `swift build`, `CODESIGN_IDENTITY=- ./build.sh` and `codesign --verify --strict --deep build/Poros.app` passed in an isolated copy. `git diff --check origin/main...HEAD` passed. The two GitHub macOS jobs for this head were cancelled. The PR summary still cites 25 tests and describes the older review state.

###### Verification limits

Native drop receipt, cancellation, delayed reads, VoiceOver speech, physical display comparisons, multi-display and full-screen interactions, glyph legibility review and the earlier transient CoreText exception remain unverified by this pass. Install, smoke, Yazi and benchmarks were not rerun.

&lt;!-- plan-review head=d20ecc4a13af3f24c604ad6eaa89e9539047f84d --&gt;


### Comment `7737638347` — `curedbylethe` (id `106576103`) (`2026-12-15T14:06:04Z`)

Canonical JSON: [`comments/7737638347.json`](comments/7737638347.json)

##### Review response

- Review: [PR #9 plan review](https://github.com/curedbylethe/poros/pull/9#pullrequestreview-6352402720)
- Reviewed head: [d20ecc4a13af3f24c604ad6eaa89e9539047f84d](https://github.com/curedbylethe/poros/commit/d20ecc4a13af3f24c604ad6eaa89e9539047f84d)
- New head: [62c96c907a0027f863b4c3c3f9cbf769192e906e](https://github.com/curedbylethe/poros/commit/62c96c907a0027f863b4c3c3f9cbf769192e906e), `d20ecc4a13af3f24c604ad6eaa89e9539047f84d..62c96c907a0027f863b4c3c3f9cbf769192e906e` (2 commits)

Outcome: 1 finding fixed, 0 already fixed, 0 not reproducible, 0 disagreed, 0 deferred; no blocking findings remain open.

| Finding | Status | Change |
|---|---|---|
| 3. The no-selection keyboard focus outline is still invisible | Fixed in [60ab7ae](https://github.com/curedbylethe/poros/commit/60ab7ae) | The outline now draws in a hit-test-transparent overlay above the scroll view and only when the table has keyboard focus with no selection. Added an offscreen focused-versus-unfocused render check for a populated manifest. [Outline](https://github.com/curedbylethe/poros/blob/62c96c907a0027f863b4c3c3f9cbf769192e906e/Sources/QuickDrop/ManifestView.swift#L252-L266) · [Visibility update](https://github.com/curedbylethe/poros/blob/62c96c907a0027f863b4c3c3f9cbf769192e906e/Sources/QuickDrop/ManifestView.swift#L485-L486) · [Render test](https://github.com/curedbylethe/poros/blob/62c96c907a0027f863b4c3c3f9cbf769192e906e/Tests/PorosGUITests/ManifestFocusRenderTests.swift#L77-L108) |

Verified at 62c96c9: `swift build`, `swift test` (30 PorosCoreTests and 1 PorosGUITests passed), `CODESIGN_IDENTITY=- ./build.sh`, `codesign --verify --strict --deep build/Poros.app`, `zsh verification/install.zsh`, `python3 verification/smoke.py` and `git diff --check` all passed. `python3 verification/yazi.py`, benchmarks, native drop receipt checks, physical display checks and VoiceOver checks were not run.

Ready for re-review at 62c96c907a0027f863b4c3c3f9cbf769192e906e.

&lt;!-- review-response to=https://github.com/curedbylethe/poros/pull/9#pullrequestreview-6352402720 head=62c96c907a0027f863b4c3c3f9cbf769192e906e --&gt;


## Inline Review Threads

_No inline review comments._
