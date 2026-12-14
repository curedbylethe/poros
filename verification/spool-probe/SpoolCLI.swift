import AppKit
import CryptoKit
import Darwin
import Foundation

private let cloneFlags: UInt32 = 0x0001 | 0x0002 | 0x0008 | 0x0010 // CLONE_NOFOLLOW | CLONE_NOOWNERCOPY | CLONE_NOFOLLOW_ANY | CLONE_RESOLVE_BENEATH
private let maxBatchCount = 20
private let defaultMaxCopyBytes: UInt64 = 128 * 1024 * 1024
private let defaultMaxTotalBytes: UInt64 = 1024 * 1024 * 1024
private let quarantineXattr = "com.apple.quarantine"

let usage = """
spool-cli add [--] PATH... | spool-cli add --stdin0
spool-cli stage-only [--keep] [--hash] [--] PATH...
spool-cli show | hide | clear | gc | remove ID
spool-cli list [--json] | status [--json]
spool-cli debug-drag-start ID | debug-drag-end ID
"""

struct FileKey: Hashable {
    let dev: dev_t
    let ino: ino_t
}

struct OpenedSource {
    let fd: Int32
    let filename: String
    let size: UInt64
    let key: FileKey
    let dev: dev_t
}

struct StagedTiming: Encodable {
    let objectId: String
    let filename: String
    let size: UInt64
    let method: String
    let stageNs: UInt64
    let hardenNs: UInt64
    let cloneErrno: Int32
    let sha256: String?
}

struct StageOnlyOutput: Encodable {
    let batchId: String
    let totalNs: UInt64
    let results: [StagedTiming]
}

func envUInt64(_ key: String, defaultValue: UInt64) -> UInt64 {
    if let raw = ProcessInfo.processInfo.environment[key], let val = UInt64(raw) {
        return val
    }
    return defaultValue
}

func envBool(_ key: String) -> Bool {
    ProcessInfo.processInfo.environment[key] == "1"
}

func nowNs() -> UInt64 {
    DispatchTime.now().uptimeNanoseconds
}

func adjacentAppURL() -> URL {
    let cliURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    return cliURL.deletingLastPathComponent().appendingPathComponent("SpoolProbe.app").resolvingSymlinksInPath()
}

func verifyPeer(_ fd: Int32) throws {
    let app = adjacentAppURL()
    var pid: pid_t = 0
    var size = socklen_t(MemoryLayout.size(ofValue: pid))
    guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0,
          let peer = NSRunningApplication(processIdentifier: pid),
          peer.bundleIdentifier == "org.poros.SpoolProbe",
          peer.bundleURL?.resolvingSymlinksInPath().path == app.path else {
        throw SpoolServiceError.unsafe
    }
}

func launchGUI() throws {
    let app = adjacentAppURL()
    guard Bundle(url: app)?.bundleIdentifier == "org.poros.SpoolProbe",
          Bundle(url: app)?.executableURL?.lastPathComponent == "SpoolProbeGUI" else {
        throw SpoolServiceError.launch
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.addsToRecentItems = false
    config.allowsRunningApplicationSubstitution = false
    if let root = ProcessInfo.processInfo.environment["POROS_SPOOL_PROBE_ROOT"], !root.isEmpty {
        config.environment["POROS_SPOOL_PROBE_ROOT"] = root
    }
    let done = DispatchSemaphore(value: 0)
    var success = false
    NSWorkspace.shared.openApplication(at: app, configuration: config) { running, error in
        success = error == nil && running?.bundleURL?.resolvingSymlinksInPath().path == app.path
        done.signal()
    }
    guard done.wait(timeout: .now() + 6) == .success, success else {
        throw SpoolServiceError.launch
    }
}

func readStdinPaths() throws -> [String] {
    var data = Data()
    while let chunk = try FileHandle.standardInput.read(upToCount: SpoolRequest.limit + 1 - data.count), !chunk.isEmpty {
        data.append(chunk)
        guard data.count <= SpoolRequest.limit else { throw SpoolFailure.rejected }
    }
    guard data.count <= SpoolRequest.limit else { throw SpoolFailure.rejected }
    guard data.last == 0 else { throw SpoolFailure.usage }
    let fields = data.dropLast().split(separator: 0, omittingEmptySubsequences: false)
    guard fields.count <= 256 else { throw SpoolFailure.rejected }
    return try fields.map {
        guard !$0.isEmpty, let path = String(bytes: $0, encoding: .utf8) else { throw SpoolFailure.usage }
        return path
    }
}

func openAndValidateSources(_ rawPaths: [String], cwd: String, maxTotalBytes: UInt64) throws -> ([OpenedSource], Int?, SpoolFailure?) {
    guard !rawPaths.isEmpty, rawPaths.count <= 256 else {
        return ([], nil, .rejected)
    }

    var opened: [OpenedSource] = []
    var seenKeys = Set<FileKey>()
    var batchBytes: UInt64 = 0

    func closeAll() {
        for item in opened { close(item.fd) }
    }

    for (index, raw) in rawPaths.enumerated() {
        guard !raw.isEmpty, !raw.utf8.contains(0), raw.utf8.count < Int(PATH_MAX) else {
            closeAll()
            return ([], index, .rejected)
        }
        let absPath = raw.hasPrefix("/") ? raw : (cwd + "/" + raw)

        let fd = open(absPath, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        if fd < 0 {
            let err = errno
            closeAll()
            let failure: SpoolFailure = (err == ENOENT || err == ENOTDIR) ? .missing : .denied
            return ([], index, failure)
        }

        var st = stat()
        guard fstat(fd, &st) == 0 else {
            close(fd)
            closeAll()
            return ([], index, .denied)
        }

        guard (st.st_mode & S_IFMT) == S_IFREG else {
            close(fd)
            closeAll()
            return ([], index, .rejected)
        }

        var fs = statfs()
        guard fstatfs(fd, &fs) == 0, (fs.f_flags & UInt32(MNT_LOCAL)) != 0 else {
            close(fd)
            closeAll()
            return ([], index, .rejected)
        }

        let filename = URL(fileURLWithPath: absPath).lastPathComponent
        guard validateFilename(filename), st.st_size >= 0 else {
            close(fd)
            closeAll()
            return ([], index, .rejected)
        }

        let key = FileKey(dev: st.st_dev, ino: st.st_ino)
        if !seenKeys.insert(key).inserted {
            close(fd)
            continue
        }

        guard opened.count < maxBatchCount else {
            close(fd)
            closeAll()
            return ([], index, .rejected)
        }

        let size = UInt64(st.st_size)
        let (nextTotal, overflow) = batchBytes.addingReportingOverflow(size)
        guard !overflow, nextTotal <= maxTotalBytes else {
            close(fd)
            closeAll()
            return ([], index, .rejected)
        }
        batchBytes = nextTotal

        opened.append(OpenedSource(fd: fd, filename: filename, size: size, key: key, dev: st.st_dev))
    }

    return (opened, nil, nil)
}

func copyQuarantineXattr(from srcFD: Int32, to dstFD: Int32) {
    let len = fgetxattr(srcFD, quarantineXattr, nil, 0, 0, 0)
    guard len > 0, len <= 64 * 1024 else { return }
    var buf = [UInt8](repeating: 0, count: len)
    let readLen = fgetxattr(srcFD, quarantineXattr, &buf, buf.count, 0, 0)
    guard readLen > 0 else { return }
    _ = fsetxattr(dstFD, quarantineXattr, buf, readLen, 0, 0)
}

func stripNonQuarantineXattrs(fd: Int32) {
    let listLen = flistxattr(fd, nil, 0, 0)
    guard listLen > 0 else { return }
    var buf = [CChar](repeating: 0, count: listLen)
    let actual = flistxattr(fd, &buf, buf.count, 0)
    guard actual > 0 else { return }

    var idx = 0
    while idx < actual {
        let name = buf.withUnsafeBufferPointer { ptr -> String in
            String(cString: ptr.baseAddress! + idx)
        }
        if !name.isEmpty && name != quarantineXattr {
            _ = fremovexattr(fd, name, 0)
        }
        idx += name.utf8.count + 1
    }
}

func descriptorCopy(srcFD: Int32, dstDirFD: Int32, filename: String, expectedSize: UInt64, maxCopyBytes: UInt64) throws {
    guard expectedSize <= maxCopyBytes else { throw SpoolFailure.rejected }

    let dstFD = openat(dstDirFD, filename, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard dstFD >= 0 else {
        let err = errno
        throw (err == ENOSPC || err == EDQUOT) ? SpoolFailure.rejected : SpoolFailure.unavailable
    }

    var succeeded = false
    defer {
        close(dstFD)
        if !succeeded {
            _ = unlinkat(dstDirFD, filename, 0)
        }
    }

    let chunkSize = 256 * 1024
    var buffer = [UInt8](repeating: 0, count: chunkSize)
    var offset: off_t = 0
    var totalWritten: UInt64 = 0

    while true {
        let n = buffer.withUnsafeMutableBytes { ptr -> Int in
            pread(srcFD, ptr.baseAddress!, chunkSize, offset)
        }
        if n < 0 {
            if errno == EINTR { continue }
            throw SpoolFailure.denied
        }
        if n == 0 { break }
        offset += off_t(n)
        totalWritten += UInt64(n)
        guard totalWritten <= maxCopyBytes else { throw SpoolFailure.rejected }

        var written = 0
        while written < n {
            let w = buffer.withUnsafeBytes { ptr -> Int in
                Darwin.write(dstFD, ptr.baseAddress! + written, n - written)
            }
            if w < 0 {
                if errno == EINTR { continue }
                let err = errno
                throw (err == ENOSPC || err == EDQUOT) ? SpoolFailure.rejected : SpoolFailure.unavailable
            }
            written += w
        }
    }

    copyQuarantineXattr(from: srcFD, to: dstFD)
    succeeded = true
}

func hardenStagedFile(objDirFD: Int32, filename: String, expectedDev: dev_t) throws -> UInt64 {
    let dstFD = openat(objDirFD, filename, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
    guard dstFD >= 0 else { throw SpoolFailure.rejected }
    defer { close(dstFD) }

    var st = stat()
    guard fstat(dstFD, &st) == 0,
          (st.st_mode & S_IFMT) == S_IFREG,
          st.st_uid == geteuid(),
          st.st_nlink == 1,
          st.st_dev == expectedDev else {
        throw SpoolFailure.rejected
    }

    // Clear BSD flags (e.g., UF_IMMUTABLE / UF_APPEND copied by clone) before xattr/mode changes.
    _ = fchflags(dstFD, 0)
    // Ensure owner write bit temporarily so fremovexattr succeeds even if source had 0400/0444.
    _ = fchmod(dstFD, 0o600)
    stripNonQuarantineXattrs(fd: dstFD)
    guard fchmod(dstFD, 0o400) == 0 else {
        throw SpoolFailure.unavailable
    }

    return st.st_size >= 0 ? UInt64(st.st_size) : 0
}

func sha256OfStaged(objDirFD: Int32, filename: String) -> String? {
    let fd = openat(objDirFD, filename, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    var hasher = SHA256()
    var buf = [UInt8](repeating: 0, count: 256 * 1024)
    while true {
        let n = read(fd, &buf, buf.count)
        if n < 0 {
            if errno == EINTR { continue }
            return nil
        }
        if n == 0 { break }
        hasher.update(data: Data(buf[0..<n]))
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
}

func stageBatch(
    sources: [OpenedSource],
    paths: SpoolPaths,
    computeHash: Bool
) throws -> (batchId: UUID, batchPath: String, lockFD: Int32, refs: [StagedRef], timings: [StagedTiming]) {
    let batchId = UUID()
    let batchPath = paths.stagingDir + "/" + batchId.uuidString
    guard mkdir(batchPath, 0o700) == 0 else { throw SpoolFailure.unavailable }

    var lockFD: Int32 = -1
    var keepBatchDir = false
    defer {
        if !keepBatchDir {
            if lockFD >= 0 { close(lockFD) }
            removeDirTreeByPath(batchPath)
        }
    }

    let (batchFD, batchDev) = try openVerifiedDir(path: batchPath)
    defer { close(batchFD) }

    lockFD = openat(batchFD, ".lock", O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
        throw SpoolFailure.unavailable
    }

    let forceCopy = envBool("SPOOL_PROBE_FORCE_COPY")
    let maxCopyBytes = envUInt64("SPOOL_PROBE_MAX_COPY_BYTES", defaultValue: defaultMaxCopyBytes)

    var refs: [StagedRef] = []
    var timings: [StagedTiming] = []

    for src in sources {
        let objId = UUID()
        guard mkdirat(batchFD, objId.uuidString, 0o700) == 0 else {
            throw SpoolFailure.unavailable
        }
        let objDirFD = try openVerifiedSubdir(parentFD: batchFD, name: objId.uuidString, expectedDev: batchDev)
        defer { close(objDirFD) }

        let t0 = nowNs()
        var method = "clone"
        var cloneErrno: Int32 = 0

        if forceCopy {
            method = "copy"
            try descriptorCopy(
                srcFD: src.fd,
                dstDirFD: objDirFD,
                filename: src.filename,
                expectedSize: src.size,
                maxCopyBytes: maxCopyBytes
            )
        } else {
            let rc = filenameCStringCall(src.filename) { cName in
                fclonefileat(src.fd, objDirFD, cName, cloneFlags)
            }
            if rc != 0 {
                cloneErrno = errno
                if cloneErrno == EXDEV || cloneErrno == ENOTSUP || cloneErrno == EOPNOTSUPP {
                    method = "copy"
                    try descriptorCopy(
                        srcFD: src.fd,
                        dstDirFD: objDirFD,
                        filename: src.filename,
                        expectedSize: src.size,
                        maxCopyBytes: maxCopyBytes
                    )
                } else if cloneErrno == EACCES || cloneErrno == EPERM {
                    throw SpoolFailure.denied
                } else {
                    throw SpoolFailure.rejected
                }
            }
        }
        let t1 = nowNs()

        let actualSize = try hardenStagedFile(objDirFD: objDirFD, filename: src.filename, expectedDev: batchDev)
        let t2 = nowNs()

        let digest = computeHash ? sha256OfStaged(objDirFD: objDirFD, filename: src.filename) : nil
        refs.append(StagedRef(objectId: objId, filename: src.filename, size: actualSize, method: method))
        timings.append(StagedTiming(
            objectId: objId.uuidString,
            filename: src.filename,
            size: actualSize,
            method: method,
            stageNs: t1 - t0,
            hardenNs: t2 - t1,
            cloneErrno: cloneErrno,
            sha256: digest
        ))
    }

    keepBatchDir = true
    return (batchId, batchPath, lockFD, refs, timings)
}

func filenameCStringCall<T>(_ name: String, _ body: (UnsafePointer<CChar>) -> T) -> T {
    name.withCString(body)
}

func printJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

@main
struct SpoolCLIMain {
    static func main() {
        var operation = "arguments"
        var rawPathsForError: [String] = []

        do {
            let args = Array(CommandLine.arguments.dropFirst())
            guard let first = args.first else {
                print(usage)
                exit(0)
            }
            if first == "help" || first == "--help" {
                print(usage)
                exit(0)
            }
            operation = first

            let maxTotalBytes = envUInt64("SPOOL_PROBE_MAX_BYTES", defaultValue: defaultMaxTotalBytes)

            func makePathsAndEndpoint() throws -> (SpoolPaths, SpoolEndpoint) {
                let paths = try SpoolPaths()
                try paths.ensureLayout()
                let endpoint = try SpoolEndpoint(paths: paths)
                return (paths, endpoint)
            }

            switch first {
            case "stage-only":
                var rest = args.dropFirst()
                var keep = false
                var computeHash = false
                while let head = rest.first, head.hasPrefix("--"), head != "--" {
                    if head == "--keep" { keep = true }
                    else if head == "--hash" { computeHash = true }
                    else { throw SpoolFailure.usage }
                    rest = rest.dropFirst()
                }
                if rest.first == "--" { rest = rest.dropFirst() }
                let inputPaths = Array(rest)
                guard !inputPaths.isEmpty else { throw SpoolFailure.usage }
                rawPathsForError = inputPaths

                let tStart = nowNs()
                let (sources, failIdx, failCode) = try openAndValidateSources(
                    inputPaths,
                    cwd: FileManager.default.currentDirectoryPath,
                    maxTotalBytes: maxTotalBytes
                )
                if let failCode {
                    if let failIdx {
                        fputs("spool-cli: stage-only: \(failCode.message) \(inputPaths[failIdx])\n", stderr)
                    }
                    exit(failCode.rawValue)
                }
                defer { for s in sources { close(s.fd) } }

                let (paths, _) = try makePathsAndEndpoint()
                let delayMs = envUInt64("SPOOL_PROBE_DELAY_AFTER_OPEN_MS", defaultValue: 0)
                if delayMs > 0 { usleep(useconds_t(delayMs * 1000)) }

                let staged = try stageBatch(sources: sources, paths: paths, computeHash: computeHash)
                let tEnd = nowNs()
                close(staged.lockFD)
                if !keep {
                    removeDirTreeByPath(staged.batchPath)
                }
                try printJSON(StageOnlyOutput(batchId: staged.batchId.uuidString, totalNs: tEnd - tStart, results: staged.timings))

            case "add":
                var rest = args.dropFirst()
                var inputPaths: [String]
                if rest == ["--stdin0"] {
                    inputPaths = try readStdinPaths()
                } else {
                    if rest.first == "--" { rest = rest.dropFirst() }
                    else if rest.contains(where: { $0.hasPrefix("-") }) { throw SpoolFailure.usage }
                    inputPaths = Array(rest)
                }
                guard !inputPaths.isEmpty else { throw SpoolFailure.usage }
                rawPathsForError = inputPaths

                let (sources, failIdx, failCode) = try openAndValidateSources(
                    inputPaths,
                    cwd: FileManager.default.currentDirectoryPath,
                    maxTotalBytes: maxTotalBytes
                )
                if let failCode {
                    if let failIdx {
                        fputs("spool-cli: add: \(failCode.message) \(inputPaths[failIdx])\n", stderr)
                    }
                    exit(failCode.rawValue)
                }

                let (paths, endpoint) = try {
                    do {
                        return try makePathsAndEndpoint()
                    } catch {
                        for s in sources { close(s.fd) }
                        throw error
                    }
                }()

                let delayMs = envUInt64("SPOOL_PROBE_DELAY_AFTER_OPEN_MS", defaultValue: 0)
                if delayMs > 0 { usleep(useconds_t(delayMs * 1000)) }

                let staged: (batchId: UUID, batchPath: String, lockFD: Int32, refs: [StagedRef], timings: [StagedTiming])
                do {
                    staged = try stageBatch(sources: sources, paths: paths, computeHash: false)
                } catch {
                    for s in sources { close(s.fd) }
                    throw error
                }
                // Close source descriptors immediately after staging and before IPC/exit.
                for s in sources { close(s.fd) }

                if envBool("SPOOL_PROBE_CRASH_AFTER_STAGE") {
                    close(staged.lockFD)
                    exit(99)
                }

                let req = SpoolRequest(op: .add, batchId: staged.batchId, objects: staged.refs)
                do {
                    _ = try endpoint.send(req, verify: verifyPeer, launch: launchGUI)
                    // GUI moved admitted objects out of batchPath; clean up any leftover staging dir cleanly.
                    close(staged.lockFD)
                    removeDirTreeByPath(staged.batchPath)
                } catch SpoolFailure.unknown {
                    // Lost reply: do NOT delete staging dir blindly if GUI might still be reading or committed;
                    // GUI owns objects/ and GC cleans orphaned staging once lock is released.
                    close(staged.lockFD)
                    throw SpoolFailure.unknown
                } catch {
                    close(staged.lockFD)
                    removeDirTreeByPath(staged.batchPath)
                    throw error
                }

            case "list":
                let detailed = args.count == 2 && args[1] == "--json"
                if args.count > 2 || (args.count == 2 && !detailed) { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                let reply = try endpoint.send(SpoolRequest(op: .list), verify: verifyPeer, launch: launchGUI)
                if detailed {
                    let items = (0..<reply.ids.count).map { i in
                        [
                            "id": reply.ids[i].uuidString,
                            "filename": reply.filenames[i],
                            "stagedPath": reply.stagedPaths[i],
                            "method": reply.methods[i],
                            "size": String(reply.sizes[i]),
                        ]
                    }
                    try printJSON(items)
                } else {
                    try printJSON(reply.stagedPaths)
                }

            case "status":
                let detailed = args.count == 2 && args[1] == "--json"
                if args.count > 2 || (args.count == 2 && !detailed) { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                let reply = try endpoint.send(SpoolRequest(op: .status), verify: verifyPeer, launch: launchGUI)
                let state = reply.running ? "running" : "stopped"
                if detailed {
                    struct StatusOut: Encodable {
                        let state: String
                        let count: Int
                        let activeBytes: UInt64
                        let retiredCount: Int
                        let retiredBytes: UInt64
                        let physicalObjectDirs: Int
                    }
                    try printJSON(StatusOut(
                        state: state,
                        count: reply.count,
                        activeBytes: reply.activeBytes,
                        retiredCount: reply.retiredCount,
                        retiredBytes: reply.retiredBytes,
                        physicalObjectDirs: reply.physicalObjectDirs
                    ))
                } else {
                    print("\(state) \(reply.count)")
                }

            case "remove":
                guard args.count == 2, let id = UUID(uuidString: args[1]) else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .remove, id: id), verify: verifyPeer, launch: launchGUI)

            case "clear":
                guard args.count == 1 else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .clear), verify: verifyPeer, launch: launchGUI)

            case "show":
                guard args.count == 1 else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .show), verify: verifyPeer, launch: launchGUI)

            case "hide":
                guard args.count == 1 else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .hide), verify: verifyPeer, launch: launchGUI)

            case "gc":
                guard args.count == 1 else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .gc), verify: verifyPeer, launch: launchGUI)

            case "debug-drag-start":
                guard args.count == 2, let id = UUID(uuidString: args[1]) else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .debugDragStart, id: id), verify: verifyPeer, launch: launchGUI)

            case "debug-drag-end":
                guard args.count == 2, let id = UUID(uuidString: args[1]) else { throw SpoolFailure.usage }
                let (_, endpoint) = try makePathsAndEndpoint()
                _ = try endpoint.send(SpoolRequest(op: .debugDragEnd, id: id), verify: verifyPeer, launch: launchGUI)

            default:
                throw SpoolFailure.usage
            }
        } catch let err as SpoolFailure {
            fputs("spool-cli: \(operation): \(err.message)\n", stderr)
            exit(err.rawValue)
        } catch let err as SpoolServiceError {
            fputs("spool-cli: \(operation): \(err.rawValue)\n", stderr)
            exit(SpoolFailure.unavailable.rawValue)
        } catch {
            fputs("spool-cli: \(operation): \(error)\n", stderr)
            exit(SpoolFailure.unavailable.rawValue)
        }
        _ = rawPathsForError
    }
}
