# #0014 PR #9 mini handle cannot start file drags: MiniDragView.shelf is never assigned, so mouseDragged exits at let shelf.

- 2026-12-15T13:05:13Z `issue`: PR #9 mini handle cannot start file drags: MiniDragView.shelf is never assigned, so mouseDragged exits at let shelf. [Sources/QuickDrop/Controls.swift:387]
- 2026-12-15T13:21:28Z `fix`: MiniRootView.configure(shelf:) assigns dragView.shelf; main configures miniRoot with shelf. swift build/test and build.sh pass; interactive drag receipt remains pending. [Sources/QuickDrop/MiniView.swift]
