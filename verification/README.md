# Authority decision and manual verification

Base d615156 (PR #4), derived from hnsol/clip-scylf 97bc3b4 under the [MIT license](../LICENSE). The upstream macOS 27.2 observation is not evidence for this build.

## Decision pending

Use the inherited unsandboxed, path-only socket **only for local experiments with disposable data**. Production use requires maintainer approval and proof of receiver access. No sandbox comparison, provisioned App Group, authenticated service, bookmark handoff or document-open grant has been demonstrated. Test a sandboxed GUI with explicit read-only selection before choosing a fallback. Do not send capabilities to this endpoint.

The private directory, lifetime lock and peer UID checks isolate accounts under normal filesystem permissions. UID does not authenticate code or intent. A process in the account can learn paths, probe existence and access through admission errors, change the shelf or impersonate the server. An app with greater folder access can act as a confused deputy. A malicious insertion can also change what a user drags. No automatic release occurs. Inspect the expanded selection before dragging. Directory drops may expose descendants. No confidential paths, protected folders, directories, removable or network volumes are approved for deployment. No persistent grants or FDA workaround. Matching a bundle path helps prevent accidental substitution but is not signer verification.

## Observations

The development host reports macOS 27.0.1 (26A434), arm64, Swift 6.4.2, cmux NIGHTLY. PR #4 recorded CLI submission and ordering, not destination reads. No interactive destination, version, focus result or FDA-off receiver hash has been verified here. macOS 13 and 27.2 remain untested. Automated filesystem checks run in the test process and do not establish GUI consent.

## Repeat in a disposable local account

1. Record OS and build with `sw_vers`, hardware with `uname -m`, terminal and destination versions from About. Verify Full Disk Access is off for both terminal host and Poros in Privacy & Security. Record Files and Folders consent separately. If uncertain, stop. Do not change grants to get a pass.
2. Quit Poros. From the repository run `CODESIGN_IDENTITY=- ./build.sh`, `codesign -dv --verbose=4 build/Poros.app` and `codesign -d --entitlements - build/Poros.app`. Repeat separately for a development signer when available. Start only via the paired CLI and Launch Services. Copy a text marker before the test and verify it remains pasteable afterward.
3. Open [receiver.html](receiver.html) as a local file in a browser with Web Crypto. It has no upload action. In a shell run the following. Substitute "$HOME/Desktop", "$HOME/Documents", "$HOME/Downloads" and a disposable external volume for /private/tmp in separate runs. Stop at any consent prompt and record the actor and choice. Use separate test accounts for preexisting terminal-only, GUI-only and denied folder access.

```sh
export PATH="$PWD/build:$PATH"
d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
printf 'poros fixture %s\n' "$d" > "$d/one file"
mkdir "$d/folder"
printf 'second\n' > "$d/folder/two"
ln -s "one file" "$d/link"
printf 'private\n' > "$d/denied"
chmod 000 "$d/denied"
shasum -a 256 "$d/one file" "$d/folder/two"
poros clear
poros add -- "$d/one file"
echo "$?"
poros list
```

4. After the shell prompt returns, record submission exit and GUI admission separately. Admission checks metadata and access flags only. For direct GUI read evidence, attach Xcode's debugger to the launched disposable Poros if permitted, pause and evaluate `expr -l objc++ -O -- [NSData dataWithContentsOfFile:@"/private/tmp/REPLACE/one file"]` using the fixture path. Compare bytes with `od -Ax -tx1 "$d/one file"`. Resume and detach. Record debugger interference or unavailable reads as unknown. Never bypass attach restrictions.
5. Drag from mini, then expand and repeat from selected rows. Record drag initiation separately from drop, filename, length and SHA-256. Test delayed reads, cancellation and repeated drags. Compare all hashes and names, then rehash sources. Repeat with the link, two files together and folder alone after clear. For folders Option-drag a copy to an empty Finder directory and hash the copied child. A browser file entry alone cannot prove directory contents. Smoke-test Mail and authorized Teams drafts without sending or uploading sensitive data. Skip destinations that transmit automatically.
6. Try `poros add -- "$d/one file" "$d/denied"`. Expect exit 4 and unchanged list for a normal account. After staging two readable files, rename one, create different bytes at the original path and attempt both drags before re-adding. Repeat with deletion and unmount. Expect no partial selection. Separately change the path during a delayed drop and record actual bytes. URLs cannot pin content.
7. Quit, run two cold adds concurrently from the terminal, wait for both, and check one GUI, both entries and unchanged frontmost app. Test show, hide, clear while expanded, re-add, close, restart, a second installation and an incompatible version. Record timing and prompts. Remove only the disposable fixtures after testing.

8. Put cmux and Safari on separate Spaces. Stage one disposable file in cmux. Switch to Safari and check that the mini panel remains visible and draggable. Repeat after `poros show` with the expanded panel. Test full-screen Safari and separate Stage Manager sets. Check that Safari keeps keyboard focus and that `poros hide` hides both panels across Spaces.

Record one row per attempt. A preview or exit 0 alone never counts as receipt.

| OS / signer / terminal | FDA and folder consents | Location / surface | CLI exit | GUI admission / bytes | Drag start | Receiver / version | Name / SHA-256 / failure |
|---|---|---|---|---|---|---|---|
| 27.0.1 / ad-hoc / cmux | terminal enabled, GUI unknown | both surfaces | pending | pending | pending | none | unverified |

## Local evidence for this revision

The maintainer approved only local prototype work. The terminal host had FDA enabled. Poros FDA and folder consents were unknown. No grants changed. The rebuilt app used ad-hoc signing with no added entitlements. In an isolated session with the GUI stopped, run `python3 verification/smoke.py` from the repository root after building. Quit the empty GUI afterward.

The smoke test passed on the host above. Two concurrent cold adds via Launch Services produced one combined shelf. NUL input, a directory and ordinary files under /private/tmp passed GUI metadata admission. A mode-000 file returned 4 without changing the shelf. Show and hide acknowledged, removal and clear succeeded, and the test process reread unchanged source bytes. No GUI content read, visual check or native drop was inferred. Desktop, Documents, Downloads, external volumes and destination applications were not exercised. CI covers compilation and automated tests only.

## Terminal integration on the local prototype

Use an isolated graphical session with Poros stopped and no concurrent clients. Quit between checks that require a stopped GUI. Quitting discards all shelf entries.

1. Run `swift build`, `swift test`, `CODESIGN_IDENTITY=- ./build.sh`, then `zsh verification/install.zsh`. This checks disposable destinations, conflicts, upgrades, relocation, link chains, detached CLI rejection and removal. Run `python3 verification/smoke.py` and quit the empty app.
2. Run `python3 verification/yazi.py` with Yazi 26.9.1 on PATH. The recorder checks argv, selection after failure and both confirmation choices. For real tests, install to private temporary directories as in the install check. Export `POROS_TEST_BIN="$POROS_BIN_DIR"`. Without this variable live tests use build/poros.
3. Run `python3 verification/yazi.py --live`, then repeat with `--denied` and `--limit`. Each needs exclusive use of an empty disposable shelf. Each adds the hovered item, then submits a selection. The last two expect rejection without changing the shelf. Each cancels and then confirms clear. While the installed app is running, run `python3 verification/yazi.py --unavailable` to check the build copy reports an unexpected peer. Check that upgrade refuses to run. Quit, then uninstall with the same destination variables.
4. To reproduce version mismatch, use a temporary source copy. Change request creation, validation and reply version from 2 to 3 in Shelf.swift. Build its PorosGUI, replace only the GUI in a disposable copy of the v2 bundle and re-sign the copy ad hoc. With all other copies stopped, run its bundled v2 CLI twice with `show`. Expect exit 6 and the same running PID. Quit this fixture before further tests.
5. For clipboard checks compare `swift -e 'import AppKit; print(NSPasteboard.general.changeCount)'` before and after in a quiet session. This reads only the change counter. For remote or virtual Yazi views check that add reports a local-only error and the shelf remains unchanged. Do not mount new volumes or grant permissions for this check.

Local macOS 27.0.1 arm64, ad-hoc signing, Yazi 26.9.1 in a private PTY. Installed hover, five unusual names, denied file, 21-item rejection, clear cancellation and confirmation, and conflicting service notification passed. The general pasteboard change count stayed at 524 across CLI smoke and live Yazi runs. The mismatch fixture returned 6 twice with unchanged PID. These checks used an existing account. Clean-account setup, remote and virtual views, interactive editor behavior, focus, other OS versions, development signing and FDA-off recipient hashes remain unverified. No new permission or distribution approval follows from these checks.
