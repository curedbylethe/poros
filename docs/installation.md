# Installation and lifecycle

Install Poros using Homebrew or build from source. Both methods keep `Poros.app` and `poros-cli` paired so the CLI can verify the running service.

## Prerequisites

- macOS 13 or later in a graphical session
- Swift 5.9 or later (Xcode or Command Line Tools)

Builds target the host architecture.

## Install with Homebrew

```sh
brew tap curedbylethe/tap
brew install curedbylethe/tap/poros
```

- Homebrew 7 may prompt you to run `brew trust --formula curedbylethe/tap/poros` before building.
- The formula compiles Poros locally with your Mac's Swift toolchain and signs `Poros.app` ad hoc.
- When Homebrew removes the running `Poros` executable during an upgrade or uninstall, Poros automatically quits and discards its in-memory shelf.
- If Homebrew leaves an older version on disk after an upgrade, quit that old instance with its `poros quit` command or **Quit Poros** in the menu bar.

## Build and install from source

1. Quit any running Poros instance first (quitting discards the session shelf and staged snapshots):

   ```sh
   poros quit 2>/dev/null || pkill -x Poros || true
   ```

2. Build, test, package, and install from the repository root:

   ```sh
   swift build
   swift test
   ./build.sh
   ./install.sh
   ```

3. Add the default bin directory to your `PATH` and verify the installation:

   ```sh
   export PATH="$HOME/.local/bin:$PATH"
   command -v poros
   poros status
   ```

   `poros status` should print `stopped 0`.

### Bundle layout and pairing

`./install.sh` copies the signed `build/Poros.app` bundle to `~/Applications/Poros.app` and creates a symlink at `~/.local/bin/poros` pointing to `~/Applications/Poros.app/Contents/MacOS/poros-cli`.

- The GUI binary is `Contents/MacOS/Poros` with bundle identifier `local.poros`.
- The CLI resolves its executable path to verify it lives inside `Poros.app/Contents/MacOS/poros-cli` next to `Contents/MacOS/Poros`. Copying `poros` to another directory as a standalone binary breaks pairing and fails with exit `5`.
- To run directly from a repository checkout without installing, add `$PWD/build` to `PATH` (it uses the `build/poros` symlink to `build/Poros.app/Contents/MacOS/poros-cli`).

### Code signing

`./build.sh` signs `Contents/MacOS/poros-cli` before signing `build/Poros.app` and verifies the bundle with `codesign --verify --strict --deep`.

- By default, `./build.sh` uses `CODESIGN_IDENTITY`, or the first `Apple Development` identity returned by `security find-identity -v -p codesigning`, or ad-hoc signing (`-`).
- Export `CODESIGN_IDENTITY=-` to force ad-hoc signing.

### Environment variables

All installation paths must be absolute directories you own and can write to. `./install.sh` never uses `sudo`, never registers a login item, never enables auto-updates, and never edits your shell or Yazi configuration.

| Variable | Default | Purpose |
| --- | --- | --- |
| `POROS_APP_DIR` | `~/Applications` | Directory containing `Poros.app` |
| `POROS_BIN_DIR` | `~/.local/bin` | Directory containing the `poros` symlink |
| `CODESIGN_IDENTITY` | First `Apple Development` identity, else `-` | Signing identity passed to `codesign` by `./build.sh` |

Export the same `POROS_APP_DIR` and `POROS_BIN_DIR` values for later `./install.sh upgrade` and `./install.sh uninstall` runs.

## Upgrade, move, and uninstall

### Upgrade a source installation

1. Quit the running app (`poros quit`). Never replace a running `Poros.app` bundle.
2. Rebuild and upgrade using the same `POROS_APP_DIR` and `POROS_BIN_DIR`:

   ```sh
   ./build.sh && ./install.sh upgrade
   ```

- **Exit `5` after upgrading:** See [Troubleshoot exit code 5](#troubleshoot-exit-code-5).
- **Exit `6` (incompatible protocol):** Quit the running GUI (`pkill -x Poros`), rebuild with `./build.sh`, and re-run `./install.sh upgrade`.
- **Stale install lock:** If an earlier `./install.sh` process was killed mid-run, inspect and remove `$POROS_APP_DIR/.poros.lock` once no install is active.

### Move `Poros.app`

Move only a source-installed `Poros.app` bundle while Poros is stopped (leave Homebrew Cellar bundles in place):

1. Quit Poros (`poros quit`, or `pkill -x Poros` if you already moved the app and `poros quit` exits `5`).
2. Move `Poros.app` to its new directory.
3. Inspect the existing symlink target:

   ```sh
   readlink "${POROS_BIN_DIR:-$HOME/.local/bin}/poros"
   ```

4. Only if the symlink points to the previous `Poros.app`, unlink it and create the updated symlink:

   ```sh
   unlink "${POROS_BIN_DIR:-$HOME/.local/bin}/poros"
   ln -s "/absolute/new/Poros.app/Contents/MacOS/poros-cli" "${POROS_BIN_DIR:-$HOME/.local/bin}/poros"
   ```

5. Update `POROS_APP_DIR` in your environment before running future `./install.sh` commands.

### Troubleshoot exit code 5

Exit `5` means the CLI cannot pair with a matching `Poros.app`, found a running `Poros.app` at a different bundle path, or hit an unsafe endpoint:

1. Check that `poros` on `PATH` is a symlink into `Poros.app/Contents/MacOS/poros-cli`, not a copied standalone binary:

   ```sh
   ls -l "$(command -v poros)"
   ```

2. Check for running `Poros` processes from another location:

   ```sh
   pgrep -fl Poros
   ```

3. Stop any mismatched instance with `pkill -x Poros` or **Quit Poros** in the menu bar (`poros quit` itself exits `5` when another `Poros.app` bundle is running).
4. Re-link `poros` to your moved or upgraded `Poros.app/Contents/MacOS/poros-cli`, or remove stale `PATH` entries pointing at an older installation.

### Uninstall a source installation

1. Quit Poros (`poros quit`).
2. Run the uninstaller with the same `POROS_APP_DIR` and `POROS_BIN_DIR`:

   ```sh
   ./install.sh uninstall
   ```

   `./install.sh uninstall` verifies the bundle signature, bundle identifier, and exact symlink target before deleting either path. If verification fails, inspect both paths manually.
3. Remove any optional shell completion snippets or Yazi `keymap.toml` / `plugins/poros.yazi` entries you added manually.
