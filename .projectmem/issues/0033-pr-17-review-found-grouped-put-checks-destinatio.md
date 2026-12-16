# #0033 PR #17 review found grouped Put checks destination collisions after copying, gives opaque CLI errors, and omits --as-dir shell completions.

- 2026-12-16T02:30:26Z `issue`: PR #17 review found grouped Put checks destination collisions after copying, gives opaque CLI errors, and omits --as-dir shell completions. [Sources/PorosCore/Put.swift:109]
- 2026-12-16T02:34:58Z `fix`: Check grouped destination availability before staging, preserve rename exclusivity, report syscall and option errors, and complete --as-dir in Bash, Zsh, and Fish. Swift tests, packaged smoke, and Bash/Zsh completion checks passed. Fish runtime was unavailable. [Sources/PorosCore/Put.swift:109]
