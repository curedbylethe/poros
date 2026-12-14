# #0004 Concurrent clients can observe a socket before chmod or a crash can leave that mode behind. Guard stale cleanup against unexpected nodes.

- 2026-12-13T12:58:22Z `issue`: Concurrent clients can observe a socket before chmod or a crash can leave that mode behind. Guard stale cleanup against unexpected nodes.
- 2026-12-13T12:59:14Z `attempt`: Apply restrictive GUI umask before bind, recheck node before stale cleanup, and test unsafe endpoints. (worked)
- 2026-12-13T12:59:17Z `fix`: testUnsafeEndpoints and testSocketRecoveryAndConcurrency pass after restricting creation and checking socket type.
