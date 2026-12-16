# #0030 Put's 0700 staging directory and 0600 copies inherit ACLs from destination, so another principal can retain read access despite private mode bits.

- 2026-12-15T19:39:51Z `issue`: Put's 0700 staging directory and 0600 copies inherit ACLs from destination, so another principal can retain read access despite private mode bits. [Sources/PorosCore/Put.swift:114]
- 2026-12-15T19:46:17Z `attempt`: Clear inherited staging ACL before reserving files. Regression first found read ACEs on all 20 outputs, then passed with no ACLs on the copied files. (worked)
- 2026-12-15T19:46:21Z `fix`: Clear inherited ACLs on the staging descriptor before creating copies. The 20-file inherited ACL regression and all 32 Swift tests passed at 8098461.
