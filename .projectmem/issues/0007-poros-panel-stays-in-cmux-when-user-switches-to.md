# #0007 Poros panel stays in cmux when user switches to Safari. Check Spaces and fullscreen behavior.

- 2026-12-13T13:39:06Z `issue`: Poros panel stays in cmux when user switches to Safari. Check Spaces and fullscreen behavior.
- 2026-12-13T13:41:29Z `attempt`: Applied canJoinAllSpaces, fullScreenAuxiliary and canJoinAllApplications to both panels. 15 tests, build, signature and live show passed. Safari visibility awaits human verification. Restart script lost staged path after quit. (partial)
- 2026-12-13T13:51:22Z `fix`: User confirmed cmux-to-Safari panel visibility works after d692d2b applied Spaces, full-screen and all-app collection behaviors.
