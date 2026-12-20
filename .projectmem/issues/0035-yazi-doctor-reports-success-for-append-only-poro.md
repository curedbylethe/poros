# #0035 Yazi doctor reports success for append-only Poros y/p bindings shadowed by defaults, and ignores inherited HOME for config fallback.

- 2026-12-18T03:47:21Z `issue`: Yazi doctor reports success for append-only Poros y/p bindings shadowed by defaults, and ignores inherited HOME for config fallback. [Sources/poros/Yazi.swift]
- 2026-12-18T03:47:46Z `attempt`: Respect absolute inherited HOME and flag append-only Poros bindings whose precedence depends on Yazi defaults. Added CLI regressions. (partial)
- 2026-12-18T03:48:15Z `fix`: Independent reviewer reran rebuilt CLI on Yazi 26.9.1: install honors injected HOME and doctor flags shadowable append-only Yank/Put with exit 7.
