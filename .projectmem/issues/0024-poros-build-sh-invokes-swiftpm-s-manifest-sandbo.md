# #0024 Poros build.sh invokes SwiftPM’s manifest sandbox inside Homebrew’s build sandbox. The nested sandbox fails with sandbox_apply: Operation not permitted.

- 2026-12-15T16:14:23Z `issue`: Poros build.sh invokes SwiftPM’s manifest sandbox inside Homebrew’s build sandbox. The nested sandbox fails with sandbox_apply: Operation not permitted. [build.sh:6]
- 2026-12-15T16:18:44Z `attempt`: Pass --disable-sandbox through build.sh for the formula. The final v1.0.0 Git checkout compiled and installed under Homebrew’s sandbox. (worked)
- 2026-12-15T16:18:50Z `fix`: Homebrew source install and brew test passed for the v1.0.0 tag 9ad7ca4. build.sh forwards SwiftPM arguments so the formula can disable the redundant manifest sandbox.
