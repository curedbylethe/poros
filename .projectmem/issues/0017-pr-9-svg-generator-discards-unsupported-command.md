# #0017 PR #9 SVG generator discards unsupported command letters. A relative line can pass validation and silently change generated app geometry.

- 2026-12-15T13:06:18Z `issue`: PR #9 SVG generator discards unsupported command letters. A relative line can pass validation and silently change generated app geometry. [Tools/generate-assets.swift:18]
- 2026-12-15T13:21:40Z `fix`: Tokenizer matches all ASCII command letters so unsupported commands fail explicitly; DesignAssetsTests covers relative l command. swift test 30/30 passes. [Tools/generate-assets.swift]
