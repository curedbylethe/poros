# #0016 PR #9 manifest table focus disappears with zero selected rows. Native focus ring is disabled and custom outlines require selection.

- 2026-12-15T13:06:15Z `issue`: PR #9 manifest table focus disappears with zero selected rows. Native focus ring is disabled and custom outlines require selection. [Sources/QuickDrop/ManifestView.swift:324]
- 2026-12-15T13:21:37Z `fix`: ManifestRootView draws a 2 px focus outline around scrollView.frame when the table is keyboard-focused with no selection, and redraws on focus changes. swift build/test and build.sh pass; physical display check pending. [Sources/QuickDrop/ManifestView.swift]
