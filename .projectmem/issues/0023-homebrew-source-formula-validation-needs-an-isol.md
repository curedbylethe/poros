# #0023 Homebrew source formula validation needs an isolated prefix and API cache to avoid writing to the installed Homebrew repository.

- 2026-12-15T16:11:43Z `issue`: Homebrew source formula validation needs an isolated prefix and API cache to avoid writing to the installed Homebrew repository.
- 2026-12-15T16:12:11Z `attempt`: With cached Homebrew API metadata, the isolated prefix avoids a core checkout. Homebrew 7 rejects a direct formula path, so test via an isolated local tap. (partial)
- 2026-12-15T16:12:51Z `attempt`: An isolated tap plus XDG_CONFIG_HOME passed trust and source checksum verification. The managed shell denied Homebrew’s local Unix socket bind during installation. (partial)
- 2026-12-15T16:13:26Z `attempt`: Outside the managed shell, Homebrew's nested build sandbox rejected the temporary brew executable because the build process could write to it. (failed)
- 2026-12-15T16:18:53Z `fix`: brew install and brew test passed with a temporary prefix, API cache, isolated tap trust, and a bare clone in /private/tmp. The normal Homebrew installation was untouched.
