# #0001 Socket.swift fails to compile when copying signed CChar into raw address bytes.

- 2026-12-13T12:55:29Z `issue`: Socket.swift fails to compile when copying signed CChar into raw address bytes.
- 2026-12-13T12:56:32Z `attempt`: Copy UTF-8 bytes into zero-initialized sockaddr_un. Release build passed. (worked)
- 2026-12-13T12:56:36Z `fix`: Socket.swift uses path.utf8. ./build.sh built both products.
