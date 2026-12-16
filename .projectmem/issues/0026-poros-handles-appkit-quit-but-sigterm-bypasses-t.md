# #0026 Poros handles AppKit Quit but SIGTERM bypasses the delegate, leaving staged files for the next startup cleanup.

- 2026-12-15T16:42:34Z `issue`: Poros handles AppKit Quit but SIGTERM bypasses the delegate, leaving staged files for the next startup cleanup. [Sources/QuickDrop/main.swift:228]
- 2026-12-15T16:45:48Z `attempt`: Handle SIGTERM and SIGINT with main-queue DispatchSource handlers that request AppKit termination. Live tests for both signals confirmed immediate snapshot removal and preservation of the original. (worked)
- 2026-12-15T16:45:57Z `fix`: Local commit e47a90d routes SIGTERM and SIGINT through AppKit Quit. 30 Swift tests, installer and Yazi checks, and live smoke tests for both signals passed. Homebrew does not signal the running GUI before replacing its bundle.
