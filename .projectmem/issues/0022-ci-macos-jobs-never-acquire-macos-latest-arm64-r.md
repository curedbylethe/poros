# #0022 CI macOS jobs never acquire macos-latest arm64 runner and cancel after 15 minutes

- 2026-12-15T15:23:44Z `issue`: CI macOS jobs never acquire macos-latest arm64 runner and cancel after 15 minutes [.github/workflows/macos.yml:7]
- 2026-12-15T15:38:16Z `attempt`: Switched CI to macos-15-intel and removed CLONE_NOFOLLOW_ANY/CLONE_RESOLVE_BENEATH from fclonefileat flags (worked)
- 2026-12-15T15:38:20Z `fix`: CI passed on macos-15-intel (run 49577965465): swift build, swift test, build.sh, codesign verify; clone flags reduced to CLONE_NOFOLLOW | CLONE_NOOWNERCOPY
