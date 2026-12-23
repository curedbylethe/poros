# Poros

[日本語](README_ja.md) · [简体中文](README_zh-CN.md) · [MIT](LICENSE) · [Verification record](verification/README.md)

Poros stages local files from a macOS terminal or by dragging local and promised files onto its floating shelf as copy-only point-in-time snapshots. Drag files out of the shelf into any app, or run `poros put` to copy them into a directory. Poros never monitors or changes the general clipboard.

Poros began as a fork of [clip-scylf](https://github.com/hnsol/clip-scylf) by hann-solo. The [GitHub history archive](https://github.com/curedbylethe/poros/tree/forge-history) preserves issues and pull requests from the original Poros repository.

![Poros demo: select files in Yazi, stage them with ; y, reveal the floating shelf, and drag a staged file into Finder](docs/assets/poros-demo.gif)

Use ordinary regular local files in a trusted single-user account. Other processes running as your user can list, copy, or modify the shelf. Leave Full Disk Access off; dropping files directly from **Desktop**, **Documents**, or **Downloads** onto Poros may trigger macOS's per-folder Files & Folders prompt for `Poros.app`. See the [verification record](verification/README.md) for native drag coverage.

## Prerequisites

- macOS 13 or later in a graphical session
- Swift 5.9 or later (Xcode or Command Line Tools)

## Install with Homebrew

```sh
brew tap curedbylethe/tap
brew install curedbylethe/tap/poros
```

Homebrew 7 may ask you to run `brew trust --formula curedbylethe/tap/poros` first. The formula compiles Poros locally and signs `Poros.app` ad hoc. When Homebrew removes a running executable during upgrade or removal, Poros quits automatically and discards its shelf. If an older version stays on disk after an upgrade, run its `poros quit` command or choose **Quit Poros** from the menu bar.

For source builds, custom directories, upgrades, moving `Poros.app`, or uninstalling, see [Installation and lifecycle](docs/installation.md).

## Try your first transfer

1. Make sure the shelf has room for one more item, then stage a disposable test file.

   ```sh
   d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
   sample="sample ${d##*/}.txt"
   printf 'hello poros\n' > "$d/$sample"
   poros add -- "$d/$sample"
   printf '%s\n' "$sample"
   poros list --json
   ```

   `poros add` launches Poros in the background and opens the floating mini panel in the bottom-left corner without stealing terminal focus.
   Find the printed sample filename in the JSON output. Set `id` to its `id` value.

   ```sh
   id='PASTE-SAMPLE-UUID-HERE'
   ```

2. Transfer the sample using the floating shelf or the CLI.
   - **Drag from the mini panel:** Click the mini panel or run `poros show` to open **Transfer manifest**. Select the sample row and drag it.
   - **Copy from the CLI:**
     ```sh
     mkdir "$d/export"
     poros put "$id" --to "$d/export"
     ```
3. Remove the sample snapshot and its temporary folder.

   ```sh
   poros remove "$id"
   rm -rf "$d"
   ```

Editing, renaming, or deleting the original file after `poros add` or drag-in staging does not alter staged snapshots. You can also stage files by dragging local files or promised files from apps such as Mail, Photos, and Safari onto **Transfer manifest** or the mini panel (choose **Show mini window** from the menu bar to open it when empty). Clearing the shelf or quitting Poros deletes staged snapshots and leaves original files untouched.

## Documentation by audience

### First-time users and daily use

- [CLI and shelf reference](docs/cli-reference.md) — every command, `add` and `put` selector syntax, floating panel controls, snapshot limits, and exit codes.
- [Installation and lifecycle](docs/installation.md) — source builds, `./install.sh`, environment variables, upgrades, moving `Poros.app`, and uninstalling.
- [Yazi integration](examples/yazi/README.md) — installation, `doctor` diagnostics, and Yank/Put bindings for Yazi 26.9.1.

### Integration authors

- [Terminal workflows and integrations](docs/integrations.md) — safe shell pipelines, static shell completions, Helix caveats, and authoring guidelines for external adapters.
- [Yazi integration](examples/yazi/README.md) — packaged plugin architecture, `install` and `doctor` behavior, and Yank/Put keybindings.

### Contributors

- [Prepare a release](docs/contributing.md#prepare-a-release) — preview a version, review release notes, and publish through GitHub Actions.
- [Architecture and security model](docs/architecture.md) — CLI-owned snapshot staging, shelf lifecycle, Protocol v4 IPC, `SCM_RIGHTS` descriptor release, and residual trust boundaries.
- [Contributing and verification](docs/contributing.md) — repository layout, design invariants, build and signing steps, and automated and manual verification suites.
- [Verification record](verification/README.md), [Architecture decision record](verification/decision-record.md), and [GUI redesign notes](verification/GUI-REDESIGN.md).

Derived from ClipScylf by hann-solo under the [MIT license](LICENSE).
