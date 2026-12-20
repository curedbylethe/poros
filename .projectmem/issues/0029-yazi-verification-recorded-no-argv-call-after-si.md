# #0029 Yazi verification recorded no argv call after simulated keypress on the Put release-based worktree; investigate harness timing.

- 2026-12-15T19:27:29Z `issue`: Yazi verification recorded no argv call after simulated keypress on the Put release-based worktree; investigate harness timing. [verification/yazi.py:110]
- 2026-12-15T19:31:24Z `attempt`: Reran the unchanged verification/yazi.py in the graphical host environment. It passed, so the first missing argv call was not reproducible. (worked)
- 2026-12-18T14:10:07Z `attempt`: On release stack 7df59a0, installer and CLI smoke passed but the Yazi PTY first Yank assert at line 172 saw no argv call. (failed)
- 2026-12-18T14:11:50Z `attempt`: Yazi 26.9.1 PTY suite passed after increasing only the first Yank wait from 1.2 s to 8 s in a temporary in-memory harness. Tracked harness unchanged. (worked)
