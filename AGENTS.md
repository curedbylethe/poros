# Poros engineering notes

Poros is a local SwiftPM prototype. Read README.md and verification/README.md before changing permissions, IPC or drag behavior. Retain the upstream MIT license.

- Sources/poros/main.swift parses CLI input and starts the adjacent app only for add or show.
- Sources/PorosCore owns the private socket, admission and session shelf. Validate the entire batch off the main queue. Commit on the main queue and acknowledge afterward. Never replay an uncertain mutation.
- Sources/QuickDrop/main.swift manages nonactivating AppKit panels and SwiftUI. Keep native NSURL drag writers and user-initiated release. The mini panel offers all entries.
- Do not use the general clipboard, poll for files, persist paths or change source files. Keep the 20-entry limit.
- Unsandboxed UID-only use is approved only for local experiments. Do not request FDA or transfer capabilities. Release remains blocked on issue #1.
- Run swift build, swift test and ./build.sh after changes affecting the local app. Quit the old GUI first. The paired artifacts are build/poros and build/ClipScylf.app. Verify native receipt separately using verification/README.md.
