# Poros for Yazi 26.9.1 on macOS

[Install Poros](../../README.md#build-and-install) first. From the repository root, run the following in the shell that starts Yazi.

```sh
export PATH="$HOME/.local/bin:$PATH"
config="${YAZI_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/yazi}"
mkdir -p "$config/plugins/poros.yazi"
cp -i examples/yazi/poros.yazi/main.lua "$config/plugins/poros.yazi/"
poros --version
```

Merge [keymap-snippet.toml](keymap-snippet.toml) into `$config/keymap.toml`.
Replace the old `; p` shell binding and resolve any conflicting keys. Restart
Yazi. Keep the PATH setting in your shell startup file using an absolute path
for future sessions. No Lua setup, Swift clipboard helper or shell wrapper is needed.

- `; p` adds all selected paths in the active tab. With no selection it adds the hovered item.
- `; s` shows the shelf.
- `; h` hides the shelf and keeps its entries.
- `; c` asks before clearing the entire shelf. Clearing keeps source files intact.

The plugin snapshots paths once, sorts them by byte order and runs one
`poros add -- PATH...` command with separate arguments. Use regular local
file URLs (directories, virtual, and remote URLs reject the whole batch).
Poros validates, snapshots, and enforces the 20-entry shelf limit. The plugin
leaves selection intact and reports failures in Yazi. If the result is
uncertain, check `poros list` before trying again. Only a user drag releases
files to another app.

## Check

Run `python3 verification/yazi.py` from the repository root with Yazi on PATH.
The check uses temporary files, a private Yazi configuration and a fake CLI.
For a real CLI check, reserve an empty disposable shelf and run
`python3 verification/yazi.py --live`. This opens the app and clears the test
entries. Avoid concurrent shelf changes. Check native drag receipt separately
using [verification instructions](../../verification/README.md).
