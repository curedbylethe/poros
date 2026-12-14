# #0008 Installed CLI status returns launch failure under disposable My Apps during verification/install.zsh.

- 2026-12-13T14:01:21Z `issue`: Installed CLI status returns launch failure under disposable My Apps during verification/install.zsh.
- 2026-12-13T14:03:03Z `attempt`: Normalize resolved executable URL using Foundation before bundle checks. Installed warm status and chain links pass. (worked)
- 2026-12-13T14:03:08Z `fix`: verification/install.zsh passes under /private/tmp. Foundation normalizes this prefix to /tmp for bundle URLs.
