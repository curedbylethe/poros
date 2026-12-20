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
