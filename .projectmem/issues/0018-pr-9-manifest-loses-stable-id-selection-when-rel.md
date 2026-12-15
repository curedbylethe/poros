# #0018 PR #9 manifest loses stable-ID selection when reloadData emits selection change. Remove A after selecting C in A/B/C and C becomes deselected.

- 2026-12-15T13:06:51Z `issue`: PR #9 manifest loses stable-ID selection when reloadData emits selection change. Remove A after selecting C in A/B/C and C becomes deselected. [Sources/QuickDrop/ManifestView.swift:362]
- 2026-12-15T13:21:44Z `fix`: update(items:) snapshots retained selected IDs before reloadData, restores rows from snapshot, and resynchronizes selectedIDs after reload. swift build/test and build.sh pass; interactive mouse sequence pending. [Sources/QuickDrop/ManifestView.swift]
