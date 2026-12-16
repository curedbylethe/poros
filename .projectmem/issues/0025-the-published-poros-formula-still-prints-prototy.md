# #0025 The published Poros formula still prints prototype and pending FDA-off drag verification caveats after the maintainer completed manual verification.

- 2026-12-15T16:39:24Z `issue`: The published Poros formula still prints prototype and pending FDA-off drag verification caveats after the maintainer completed manual verification. [Formula/poros.rb:20]
- 2026-12-15T16:40:45Z `attempt`: Removed the two stale formula caveat lines and published tap commit 177d610. Homebrew returned the two retained lines from the updated public formula. (worked)
- 2026-12-15T16:40:49Z `fix`: brew info --json=v2 against the updated public tap confirms the formula prints only the same-UID shelf warning and the quit-before-upgrade or uninstall reminder.
