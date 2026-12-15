# #0015 PR #9 custom drag previews pass screen coordinates to NSView.beginDraggingSession, which requires source-view coordinates. Footer previews start offset from the pointer.

- 2026-12-15T13:05:30Z `issue`: PR #9 custom drag previews pass screen coordinates to NSView.beginDraggingSession, which requires source-view coordinates. Footer previews start offset from the pointer. [Sources/QuickDrop/Controls.swift:15]
- 2026-12-15T13:21:31Z `fix`: makeStagedDraggingItems converts event location to source-view coordinates and offsets preview below pointer in flipped view. swift build/test and build.sh pass; live drag preview remains pending. [Sources/QuickDrop/Controls.swift]
