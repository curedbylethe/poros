# GUI redesign: Oblique Cut and native presentation

This note records the implementation, deviations, and unresolved checks for the
Poros interface specification. At the time of the redesign, the CLI, Protocol v3, snapshot lifecycle, drag
pinning/retention, and same-UID trust model are unchanged.

## Vector source and generated assets

`Resources/ObliqueCut.svg` is the editable vector master: a 280 x 280 viewBox
with straight polygonal paths only, `currentColor` fill, and an `evenodd`
counter for 廿. It reconstructs the three 氵 strokes, 广 roof and kinked left
upright, 廿 horizontals/verticals/counter, and 又 crossing strokes from the
approved artwork without mirroring or distortion.

`Tools/generate-assets.swift` runs from `build.sh` and derives:

- `Sources/QuickDrop/ObliqueCutGeometry.swift` for native CoreGraphics drawing.
- `Resources/AppIcon.png` and `Resources/AppIcon.icns` (cream glyph on signal
  red platform-masked tile).
- `Resources/ObliqueCutTemplate.png` and `@2x` for the status item.

No runtime SVG or web renderer is used. The template uses the full mark at
18 pt. Light and dark palettes use the selected spec tokens; dark header text
uses `#FFFFFF` and dark `CLEAR` uses foreground text with an accent underline
per the spec accessibility adjustment.

## Presentation

`Sources/QuickDrop` is AppKit-only (SwiftUI hosting removed). `Theme.swift`
isolates tokens, formatting, text/icon/mark drawing, and drag previews.
`Controls.swift` implements hover/focus controls and copy-only drag sources;
`MiniView.swift` and `ManifestView.swift` implement the 235 x 49 mini handle and
320 pt transfer manifest. `main.swift` preserves the shelf listener, GC timer,
panel visibility/new-item behavior, status menu actions, and Spaces/full-screen
collection behavior.

## Deviations

- The manifest is a borderless fixed-width 320 pt panel whose height follows
  the row count up to the visible screen frame; the list scrolls while header
  and footer stay fixed. It replaces the previous 360 x 420 titled/resizable
  window.
- Window movement uses a distinct gesture because the design has no titlebar:
  drag the manifest header, or Option-drag the mini body. Normal mini-body
  drags remain file transfers. The previous mini panel was not movable.
- The empty manifest shows `NO FILES STAGED` plus the required
  `poros add <path>` hint on two lines rather than the specimen's single line.
- Bulk `CLEAR` (more than one item) asks for confirmation; a single item clears
  immediately. Removal never deletes original files.
- Existing mini show/hide/restore animations are retained to preserve behavior;
  Reduce Motion still skips them.
- The status item uses the full Oblique Cut template at 18 pt without a
  simplified variant because it remained legible in inspected renders.

## Automated evidence (2026-12-15, macOS 27.0.1 arm64, ad-hoc signing)

- `swift build` and `swift test`: passed, 29/29 tests (including formatting
  helpers and the malformed Oblique Cut generator guard).
- `CODESIGN_IDENTITY=- ./build.sh`, `codesign --verify --strict --deep
  build/Poros.app`: passed.
- `zsh verification/install.zsh`: passed.
- `python3 verification/smoke.py`: passed.
- `python3 verification/yazi.py` (default, `--live`, `--denied`, `--limit`):
  passed. One earlier `--live` run hit a transient CoreText exception during
  row drawing; subsequent runs (including ten repeated live runs and one after
  the zero-kerning attribute cleanup) passed. Root cause is not independently
  confirmed.
- `python3 verification/benchmark-spool.py` (same setup as baseline):
  idle GUI RSS 62,192 KB (~60.7 MiB, baseline 64,256 KB), 20-item RSS
  62,976 KB (baseline 66,224 KB), cold-start median 249.5 ms (baseline
  319.5 ms), warm 100 MiB median 11.6 ms (baseline 19.5 ms). A separate
  earlier run reported idle 60,464 KB and warmer ~13.5 ms with a higher
  transient 20-item RSS sample (73,840 KB); the final sample above was
  stable and lower. Protected-folder clone SHA-256 parity remained true.

## Unresolved / pending manual checks

Native offscreen AppKit renders at 2x were inspected for light/dark, empty,
3-item and 20-item states, including selection, disabled drag, duplicate rows,
long names, and Unicode names. Actual display screenshots at 1x and Retina
could not be captured because the terminal lacked Screen Recording permission,
and a separate one-item screenshot was not captured.

The following remain human-dependent and are not claimed as verified:
independent legibility confirmation of 渡 by a Chinese-literate reader;
interactive drag-and-drop receipt, Esc cancellation, and delayed-read behavior
in external apps (Appendix B matrix); VoiceOver speech verification; and
multi-monitor/full-screen/Space interaction checks.
