# Terminal workflows and integrations

Use Poros from interactive shells, static shell completions, editors, or custom file-manager integrations. For the bundled Yazi plugin and keybindings, see [Poros for Yazi](../examples/yazi/README.md).

## Shell workflows

In Bash and Zsh, quote filename variables and pass `--` before operands so filenames with spaces or leading dashes work safely. The shell expands globs before `poros` starts.

Make sure the shelf has room for two more items. Create two sample files with unique names and choose one staging command.

```sh
d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
printf 'first\n' > "$d/one file ${d##*/}.txt"
printf 'second\n' > "$d/-dash ${d##*/}.txt"

# Stage glob matches
files=("$d"/*)
poros add -- "${files[@]}"

# Or stage via a NUL-delimited stream
# find "$d" -type f -print0 | poros add --stdin0
# fd --type f --print0 . "$d" | fzf --multi --read0 --print0 | poros add --stdin0

poros status --json
poros list --numbered
poros list --json
```

Find the sample filenames in the JSON output and copy their UUIDs. Use the UUIDs to export and remove only the sample entries. If you staged one sample, omit the second UUID and its removal command.

```sh
first='PASTE-FIRST-SAMPLE-UUID-HERE'
second='PASTE-SECOND-SAMPLE-UUID-HERE'
mkdir "$d/export"
poros put "$first" "$second" --to "$d/export"
poros remove "$first"
poros remove "$second"
rm -rf "$d"
```

### Pipeline caveats

- Use NUL-capable filters (`fd --print0`, `fzf --read0 --print0`). Canceling `fzf` with no selection emits empty input and exits with code `2`.
- `poros add --stdin0` cannot detect an upstream producer failure if complete NUL records were written before the producer exited nonzero. When producer exit status matters, write to a private temporary file, check the producer exit code, and then feed the file to `poros add --stdin0`.
- `poros add --stdin --name NAME` stages command output directly, and stages partial output if the command fails midway. See [When the upstream command fails](cli-reference.md#when-the-upstream-command-fails).
- Never retry exit `8` automatically in scripts; inspect `poros list` (or the `--to` directory for `put`) first.

## Static shell completions

Choose an optional completion script from `examples/completions/`. These scripts are static and never query the running shelf. Use absolute paths when adding them to persistent shell configuration files.

- **Bash:**
  ```sh
  source /absolute/path/to/poros/examples/completions/poros.bash
  ```
- **Zsh** (add before `autoload -Uz compinit && compinit`):
  ```zsh
  fpath=(/absolute/path/to/poros/examples/completions $fpath)
  autoload -Uz compinit && compinit
  ```
- **Fish:**
  ```fish
  source /absolute/path/to/poros/examples/completions/poros.fish
  ```

The bundled scripts complete `add`, `show`, `hide`, `clear`, `list`, `put`, `remove`, `status`, `quit`, `help`, `--help`, and `--version` (`integration` subcommands are not included in the static scripts yet).

## Editor integrations

### Yazi

Poros bundles a Yazi plugin (`examples/yazi/poros.yazi`) inside `Poros.app` and provides `poros integration install yazi` and `poros integration doctor yazi`. See [Poros for Yazi](../examples/yazi/README.md) for setup, keybindings, and checks.

### Helix

Use constant commands inside a Helix session whose inherited `PATH` includes `poros`:

```text
:sh poros show
:sh poros hide
:sh poros status
```

Per the [Helix 25.07.1 command-line documentation](https://github.com/helix-editor/helix/blob/25.07.1/book/src/command-line.md), Helix substitutes buffer names into shell command text before parsing, so quotes inside filenames can break quoting. No safe arbitrary-filename bridge is verified for Helix. To stage a saved local buffer, use a companion terminal with tab completion and `poros add -- "$file"`, or select it in Yazi. Skip unsaved and remote buffers.

## Authoring a new integration

Follow these rules when writing an adapter for another file manager, terminal app, or launcher:

1. **Invoke the CLI, not the Unix socket:** Always shell out to `poros` as a direct argument vector (`argv`) or feed NUL-delimited UTF-8 paths to `poros add --stdin0`. Never interpolate filenames into a shell string, and never connect directly to `DARWIN_USER_TEMP_DIR/poros/ipc`—the CLI enforces `Poros.app` pairing, stages APFS snapshots, and handles `SCM_RIGHTS` file descriptors for `put`.
2. **Validate local paths before staging:** Stage regular local files only. If your host application exposes virtual, archived, or remote URIs, reject them before invoking `poros add -- PATH...`, or surface `poros` stderr directly on exit `7`.
3. **Respect batch and stream limits:** Pass at most `256` operands and `20` unique files per `add` call, and keep `--stdin0` payloads at or below `128 KiB` (`131072` bytes). `--stdin` content can be up to `128 MiB`. Sort paths deterministically if your UI displays or selects in a fixed order.
4. **Select by UUID for `put`:** Call `poros list --json` and verify the response is a JSON array of objects with string `id` and `name` fields (up to 20 entries). Escape or quote `name` before rendering it in any picker UI, and pass the selected `id` UUIDs to `poros put ID... --to DIR` so concurrent shelf updates cannot swap files at a 1-based index.
5. **Surface failures and respect exit `8`:** Check both spawn errors (for example, `poros` missing from the host app's inherited `PATH`) and nonzero exit codes. Display stderr to the user, leave user selections intact on failure, and never auto-retry exit `8`.
6. **Keep user config non-destructive:** Follow the pattern in [Sources/poros/Yazi.swift](../Sources/poros/Yazi.swift) and [examples/yazi/poros.yazi/main.lua](../examples/yazi/poros.yazi/main.lua): install adapter assets atomically without overwriting customized files, preserve existing keymaps, and provide a read-only doctor check for `PATH` and keymap conflicts.
