# #0027 A running Poros can outlive the removal of its executable during Homebrew uninstall or old-keg cleanup.

- 2026-12-15T16:54:32Z `issue`: A running Poros can outlive the removal of its executable during Homebrew uninstall or old-keg cleanup. [Sources/QuickDrop/main.swift:490]
- 2026-12-15T16:58:01Z `attempt`: Vnode events trigger AppKit Quit. Live smoke unlinked a disposable executable, and brew uninstall removed the app in an isolated prefix. Both removed staged copies and preserved the original. (worked)
- 2026-12-15T16:58:24Z `fix`: Local commit 6bcf962 adds event-driven cleanup on executable removal. All 30 Swift tests, app/installer/Yazi checks, disposable unlink smoke, and actual brew uninstall in an isolated prefix passed. Unreleased.
