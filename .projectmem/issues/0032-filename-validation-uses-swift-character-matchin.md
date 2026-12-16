# #0032 Filename validation uses Swift Character matching for slashes, so a slash joined to a combining mark can evade the path separator check.

- 2026-12-16T01:49:43Z `issue`: Filename validation uses Swift Character matching for slashes, so a slash joined to a combining mark can evade the path separator check. [Sources/PorosCore/Spool.swift:86]
- 2026-12-16T01:50:01Z `attempt`: Check the filename's UTF-8 bytes for the ASCII slash delimiter. Exercise rejection with a combining mark immediately after the slash in packaged CLI smoke. (partial)
- 2026-12-16T01:51:07Z `fix`: Validate the ASCII slash delimiter in UTF-8 bytes. Packaged CLI smoke rejects a slash followed by a combining mark with usage exit 2, and Swift build and tests pass. [Sources/PorosCore/Spool.swift:86]
