# #0011 Issue #3 review 15d7ec0. Command substitution strips trailing newlines from readlink targets. A mismatched CLI link passes upgrade and uninstall checks.

- 2026-12-13T14:11:46Z `issue`: Issue #3 review 15d7ec0. Command substitution strips trailing newlines from readlink targets. A mismatched CLI link passes upgrade and uninstall checks. [install.sh:34]
- 2026-12-13T14:13:18Z `attempt`: Preserve trailing newlines with readlink -n plus sentinel in install.sh and build.sh. Added malformed-link checks. (worked)
- 2026-12-13T14:13:25Z `fix`: verification/install.zsh rejects newline-suffixed targets on both upgrade and uninstall. Ad-hoc build passes.
