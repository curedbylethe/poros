# Poros for Yazi 26.9.1 on macOS

[Build and install Poros](../../README.md#build-and-install) with `poros put`
support. The signed app includes the adapter. Run these commands in the shell
you use to launch Yazi:

```sh
export PATH="${POROS_BIN_DIR:-$HOME/.local/bin}:$PATH"
app="${POROS_APP_DIR:-$HOME/Applications}/Poros.app"
config="${YAZI_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/yazi}"
mkdir -p "$config/plugins"
cp -Ri "$app/Contents/Resources/poros.yazi" "$config/plugins/"
command -v poros
poros help
```

Confirm that `poros help` lists `poros put`. Merge the two Yank and Put entries
from [keymap-snippet.toml](keymap-snippet.toml) into `$config/keymap.toml`.
Show, Hide, and Clear are optional. Remove the old Poros `; p` Add entry.
If another binding uses `; p` or `; y`, move it or change the Poros sequence in
the snippet before merging. Yazi's ordinary `y` and `p` stay available.
Launch Yazi again from the same shell. Keep the bin directory on PATH for future
sessions. The Poros installer leaves your Yazi configuration alone.

- `; y` yanks selected files in the active tab into Poros. With no selection it yanks the hovered file.
- `; p` copies from the shelf into the active tab's directory. A single item copies immediately.
  For several items, use the displayed letter keys to toggle entries. Press Enter
  to copy the selection, `*` to copy all displayed entries, or Esc to cancel.
- `; s` shows the shelf.
- `; h` hides the shelf and keeps its entries.
- `; c` asks before clearing the entire shelf. Clearing keeps source files intact.

The plugin snapshots paths once, sorts them by byte order and runs one
`poros add -- PATH...` command with separate arguments. Use regular local
file URLs (directories, virtual, and remote URLs reject the whole batch).
Poros validates, snapshots, and enforces the 20-entry shelf limit. Put passes
the UUIDs from the displayed list to Poros, so a shelf change cannot substitute
another file. Put keeps the shelf intact and refuses to overwrite files. The
plugin leaves Yazi's selection intact and reports failures in Yazi. If a Put
result is uncertain, inspect the destination before retrying.

## Check

Run `./build.sh` and `python3 verification/yazi.py` from the repository root
with Yazi on PATH. The check loads the plugin from the built app in a private
Yazi configuration and records arguments to a fake CLI.
For a real CLI check, reserve an empty disposable shelf and run
`python3 verification/yazi.py --live`. This opens the app and clears the test
entries. Avoid concurrent shelf changes. Check native drag receipt separately
using [verification instructions](../../verification/README.md).
