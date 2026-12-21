## Tracker

- Forge: GitHub (`curedbylethe/poros`)

## Verification

- Quit any running `Poros` process before rebuilding or running verification scripts (`poros quit` or `pkill -x Poros`).
- Every pull request must pass the core CI gate: `swift build`, `swift test`, `./build.sh`, and `codesign --verify --strict --deep build/Poros.app`. Use `CODESIGN_IDENTITY=- ./build.sh` for explicit ad-hoc signing in CI.
- Run subsystem verification scripts when changing the area they cover: `zsh verification/install.zsh` for installer changes; `python3 verification/smoke.py` for CLI, IPC, or spool changes; `python3 verification/yazi.py` (and its `--live`, `--denied`, `--limit`, `--unavailable` variants as applicable) for Yazi adapter changes; `python3 verification/benchmark-spool.py` for spool or GUI performance changes.
- Automated tests do not verify interactive AppKit drag-and-drop receipt into external applications. Follow the manual native checks in `verification/README.md` and `docs/contributing.md` for drag behavior changes.

## Project memory

- Commit tracked `.projectmem/` changes (`summary.md`, `plan.md`, `PROJECT_MAP.md`, `config.toml`, `issues/`) in the same commit or pull request as the other work that produced them. Do not leave tracked projectmem changes uncommitted or split them into a separate commit.
- Files ignored in `.gitignore` (`.projectmem/.current_issue`, `.projectmem/events.jsonl`, `.projectmem/watch.pid`, `.projectmem/watch.log`, `.projectmem/structure.json`) stay uncommitted.

## Release methodology

Only maintainers run the [release procedure](../docs/contributing.md#prepare-a-release). Agents may assess readiness read-only. Never dispatch releases, bump versions, edit generated notes, create tags or publish artifacts.

1. Confirm `RELEASE_TOKEN` can write contents and pull requests in Poros. Set a separate `TAP_TOKEN` with those permissions on the tap to enable formula PRs.
2. Preview with `gh workflow run release-prep.yml --ref main -f bump_or_version=patch -f dry_run=true`. For another release, replace `patch` with `minor`, `major` or an exact version. Review the Actions output, then repeat without `-f dry_run=true`.
3. Review the release-it version update in `Info.plist` and git-cliff notes in `CHANGELOG.md`. Merge the `release/vX.Y.Z` PR into `main` only after CI passes. The merge triggers tagging and publication.
4. Check the tag against the merge commit. Verify the GoReleaser notes, Intel app ZIP, `SHA256SUMS` and artifact attestation. If enabled, check the tap PR for the tag and commit in `Formula/poros.rb`.
5. On failure, fix the cause and rerun only failed jobs in the original run. Never move a published tag.

## Pull request writing

Use a user-facing title and describe the change under `## Release notes`. Include `## Breaking changes` and `## Migration` when needed. Use `Changelog: none` only for internal changes without breaking changes. Labels group entries and never select the version.
