# #0020 PR #9 focus fix at 7587d4e draws the no-selection outline under the scroll view and row cells. At d20ecc4 an offscreen render of real ManifestRootView changed zero pixels on focusing the populated table with no selection.

- 2026-12-15T13:48:30Z `issue`: PR #9 focus fix at 7587d4e draws the no-selection outline under the scroll view and row cells. At d20ecc4 an offscreen render of real ManifestRootView changed zero pixels on focusing the populated table with no selection. [Sources/QuickDrop/ManifestView.swift:595]
- 2026-12-15T14:03:29Z `attempt`: Draw zero-selection focus outline in a hit-test-transparent overlay view above the manifest scroll view and add focused/unfocused offscreen render test [Sources/QuickDrop/ManifestView.swift:252] (worked)
- 2026-12-15T14:03:33Z `fix`: No-selection focus outline now renders above scroll view; ManifestFocusRenderTests passes with focused/unfocused render difference > 0 [Sources/QuickDrop/ManifestView.swift:252]
