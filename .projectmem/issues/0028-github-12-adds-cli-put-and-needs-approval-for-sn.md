# #0028 GitHub #12 adds CLI Put and needs approval for snapshot handoff across concurrent shelf changes and shutdown.

- 2026-12-15T19:01:18Z `issue`: GitHub #12 adds CLI Put and needs approval for snapshot handoff across concurrent shelf changes and shutdown. [Sources/PorosCore/Protocol.swift:22]
- 2026-12-15T19:23:38Z `attempt`: Implemented protocol v4 descriptor handoff and staged exclusive publication. Full gate passed on the original base. Moved patch to published main b5e952d for release-compatible verification. (worked)
- 2026-12-15T19:47:10Z `fix`: Implemented CLI Put and numbered list with protocol v4 SCM_RIGHTS, quarantine-preserving no-replacement copies, and partial write reporting. 32 tests, packaged smoke and publication race passed at 8098461.
