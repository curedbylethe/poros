# #0021 Portal manifest grows beyond five visible rows on tall displays.

- 2026-12-15T14:44:11Z `issue`: Portal manifest grows beyond five visible rows on tall displays. [Sources/QuickDrop/ManifestView.swift:409]
- 2026-12-15T14:46:23Z `attempt`: Cap the manifest viewport height at five rows while keeping all rows in the existing scroll view. The targeted GUI test failed on the old height and passed after the cap. [Sources/QuickDrop/ManifestView.swift:276] (worked)
- 2026-12-15T14:46:26Z `fix`: Manifest height is capped at five rows. testManifestStopsGrowingAtFiveRowsAndScrollsToSixth passes and confirms the sixth row remains reachable. [Sources/QuickDrop/ManifestView.swift:276]
