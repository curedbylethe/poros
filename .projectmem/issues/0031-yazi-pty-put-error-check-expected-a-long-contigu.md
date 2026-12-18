# #0031 Yazi PTY Put error check expected a long contiguous string, but native notifications draw and resize across terminal frames.

- 2026-12-15T20:36:29Z `issue`: Yazi PTY Put error check expected a long contiguous string, but native notifications draw and resize across terminal frames. [verification/yazi.py:182]
- 2026-12-15T20:37:17Z `attempt`: Use a short PutDenied recorder error so the PTY can match Yazi's native notification while it is resizing. The packaged recorder check passed. [verification/yazi.py] (worked)
- 2026-12-15T20:37:33Z `fix`: The native notification assertion matches a short recorder error. python3 verification/yazi.py passed with the signed bundle's plugin. [verification/yazi.py]
