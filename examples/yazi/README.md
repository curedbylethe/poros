# Poros for Yazi 26.9.1 on macOS

[Install Poros](../../docs/installation.md) (Homebrew puts `poros` on `PATH`; source installs link to `${POROS_BIN_DIR:-$HOME/.local/bin}/poros`). The signed `Poros.app` bundle includes the Yazi plugin and keymap snippet.

## Install and verify

Run these commands in the shell you use to launch Yazi:

```sh
export PATH="${POROS_BIN_DIR:-$HOME/.local/bin}:$PATH"
poros integration install yazi
```

1. Merge the printed **Yank** and **Put** entries into `keymap.toml` at the printed path (create `keymap.toml` if it does not exist yet). **Show**, **Hide**, and **Clear** are optional.
2. If your `keymap.toml` already uses an inline `prepend_keymap` array, add the entries inside that array.
3. Remove any older Poros `; p` **Add** entry. Pick different keys if another binding already uses `; p` or `; y`. Yazi's built-in `y` and `p` keys remain untouched.
4. Run the diagnostic check from the same shell:

   ```sh
   poros integration doctor yazi
   ```

Doctor verifies that the installed plugin matches the bundled copy, resolves `poros` and `yazi` on your current `PATH`, reports Yazi `26.9.1` as the tested version, and scans common `[mgr]` keymap layouts for missing bindings, overlapping key sequences, or `append_keymap` entries that Yazi defaults can shadow. It does not parse arbitrary TOML edge cases or inspect a running Yazi session.

Both commands look up configuration in `YAZI_CONFIG_HOME`, then `XDG_CONFIG_HOME/yazi`, then `~/.config/yazi`. Existing `keymap.toml` files are never edited automatically. If an existing `plugins/poros.yazi` differs from the bundle, move it aside manually before reinstalling. Exit `7` indicates an install plugin conflict or a `doctor` check that needs attention.

## Keybindings and behavior

Launch Yazi from the same shell with `poros` on `PATH`:

- `; y` yanks selected files in the active tab into Poros, or the hovered file when nothing is selected.
- `; p` copies from the shelf into the active tab's directory. A single staged item copies immediately. With multiple items, press the displayed letter keys to toggle entries, `Enter` to copy selected entries, `*` to copy all displayed entries, or `Esc` to cancel.
- `; s` shows **Transfer manifest**.
- `; h` hides both panels and keeps staged entries.
- `; c` prompts before clearing the shelf (original files are untouched).

The plugin snapshots paths once, sorts them by byte order, and invokes `poros add -- PATH...` with separate arguments. Use regular local files only; directories, virtual URLs, and remote URLs reject the whole batch. Poros enforces the 40-entry shelf limit (`a`-`z` for entries 1–26 and `A`-`N` for entries 27–40 in the Put picker). Put passes exact session UUIDs from `poros list --json`, keeps the shelf intact, refuses to overwrite existing files, and leaves Yazi's selection unchanged. If a Put result is uncertain, inspect the destination directory before retrying.

For authoring new integrations outside Yazi, see [Terminal workflows and integrations](../../docs/integrations.md).

## Check

Run `./build.sh` and `python3 verification/yazi.py` from the repository root with `yazi` on `PATH`. The default check runs the bundled plugin in a private Yazi configuration against a fake CLI recorder, plus `integration install` and `doctor` checks.

To test against the real CLI and GUI, reserve an empty disposable shelf and run `python3 verification/yazi.py --live` (also supports `--denied`, `--limit`, and `--unavailable`). `--live` opens the app and clears the test entries; avoid concurrent shelf edits while it runs. Verify native drag receipt separately using [Manual native verification](../../verification/README.md#manual-native-verification).
