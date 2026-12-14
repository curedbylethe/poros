# #0006 Mounted network paths passed admission and could block AppKit drag validation. Restrict prototype to local volumes.

- 2026-12-13T13:31:14Z `issue`: Mounted network paths passed admission and could block AppKit drag validation. Restrict prototype to local volumes.
- 2026-12-13T13:32:20Z `attempt`: ClipItem rejects volumes lacking MNT_LOCAL. swift test passed 15 tests on local volume. No remote mount exercised. realpath and drag checks can still block. (partial)
