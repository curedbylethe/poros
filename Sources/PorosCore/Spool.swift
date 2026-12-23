import Darwin
import Foundation

// CLONE_NOFOLLOW | CLONE_NOOWNERCOPY; destination is one validated filename, so
// newer path-resolution flags are unnecessary and break older macOS targets.
private let cloneFlags: UInt32 = 0x0001 | 0x0002
private let forbiddenBSDFlags = UInt32(UF_IMMUTABLE | UF_APPEND | SF_IMMUTABLE | SF_APPEND)

package struct SpoolPolicy {
    package var maxOperands: Int = 256
    package var maxBatchEntries: Int = 20
    package var maxShelfEntries: Int = 20
    package var maxCopyBytes: UInt64 = 128 * 1024 * 1024
    package var maxTotalBytes: UInt64 = 1024 * 1024 * 1024
    package var retentionGrace: TimeInterval = 30.0
    package var openTimeout: TimeInterval = 10.0
    package var promiseTimeout: TimeInterval = 30.0
    package var stagingLocklessGrace: TimeInterval = 5.0

    package static let quarantineXattr = "com.apple.quarantine"
    package static let resourceForkXattr = "com.apple.ResourceFork"
    package static let defaultPolicy = SpoolPolicy()

    package init(
        maxOperands: Int = 256,
        maxBatchEntries: Int = 20,
        maxShelfEntries: Int = 20,
        maxCopyBytes: UInt64 = 128 * 1024 * 1024,
        maxTotalBytes: UInt64 = 1024 * 1024 * 1024,
        retentionGrace: TimeInterval = 30.0,
        openTimeout: TimeInterval = 10.0,
        promiseTimeout: TimeInterval = 30.0,
        stagingLocklessGrace: TimeInterval = 5.0
    ) {
        self.maxOperands = maxOperands
        self.maxBatchEntries = maxBatchEntries
        self.maxShelfEntries = maxShelfEntries
        self.maxCopyBytes = maxCopyBytes
        self.maxTotalBytes = maxTotalBytes
        self.retentionGrace = retentionGrace
        self.openTimeout = openTimeout
        self.promiseTimeout = promiseTimeout
        self.stagingLocklessGrace = stagingLocklessGrace
    }
}

package struct SpoolLayout {
    package let root: String
    package let ipcPath: String
    package let spoolDir: String
    package let stagingDir: String
    package let objectsDir: String

    package init() throws {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let count = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
        guard count > 0 && count <= buffer.count else { throw Failure.unavailable }
        let tempDir = String(cString: buffer)
        let dir = tempDir.hasSuffix("/") ? tempDir + "poros" : tempDir + "/poros"
        try self.init(directory: dir)
    }

    package init(directory: String) throws {
        root = directory
        ipcPath = directory + "/ipc"
        spoolDir = directory + "/spool"
        stagingDir = spoolDir + "/staging"
        objectsDir = spoolDir + "/objects"
        guard ipcPath.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path) else {
            throw Failure.unavailable
        }
    }

    package func ensureRoot() throws {
        try ensurePrivateDir(root)
    }

    package func ensureSpoolDirs() throws {
        try ensurePrivateDir(root)
        try ensurePrivateDir(spoolDir)
        try ensurePrivateDir(stagingDir)
        try ensurePrivateDir(objectsDir)
    }

    package static func isValidFilename(_ name: String) -> Bool {
        !name.isEmpty
            && name != "."
            && name != ".."
            && !name.utf8.contains(UInt8(ascii: "/"))
            && !name.utf8.contains(0)
            && name.utf8.count <= 255
    }
}

private func ensurePrivateDir(_ path: String) throws {
    if mkdir(path, 0o700) != 0 && errno != EEXIST {
        throw Failure.unavailable
    }
    var info = stat()
    guard lstat(path, &info) == 0,
          info.st_uid == geteuid(),
          (info.st_mode & (S_IFMT | 0o777)) == (S_IFDIR | 0o700) else {
        throw ServiceError.unsafe
    }
}

package struct VerifiedObjectMeta: Equatable {
    package let dev: dev_t
    package let ino: ino_t
    package let birth: timespec
    package let size: UInt64

    package static func == (lhs: VerifiedObjectMeta, rhs: VerifiedObjectMeta) -> Bool {
        lhs.dev == rhs.dev
            && lhs.ino == rhs.ino
            && lhs.birth.tv_sec == rhs.birth.tv_sec
            && lhs.birth.tv_nsec == rhs.birth.tv_nsec
            && lhs.size == rhs.size
    }
}

package func openVerifiedDir(path: String, expectedDev: dev_t? = nil) throws -> (fd: Int32, dev: dev_t) {
    let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { throw Failure.unavailable }
    var info = stat()
    guard fstat(fd, &info) == 0,
          (info.st_mode & S_IFMT) == S_IFDIR,
          info.st_uid == geteuid(),
          (info.st_mode & 0o777) == 0o700 else {
        close(fd)
        throw Failure.rejected
    }
    if let expectedDev, info.st_dev != expectedDev {
        close(fd)
        throw Failure.rejected
    }
    return (fd, info.st_dev)
}

package func openVerifiedSubdir(parentFD: Int32, name: String, expectedDev: dev_t) throws -> Int32 {
    guard SpoolLayout.isValidFilename(name) else { throw Failure.rejected }
    let fd = openat(parentFD, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { throw Failure.rejected }
    var info = stat()
    guard fstat(fd, &info) == 0,
          (info.st_mode & S_IFMT) == S_IFDIR,
          info.st_uid == geteuid(),
          (info.st_mode & 0o777) == 0o700,
          info.st_dev == expectedDev else {
        close(fd)
        throw Failure.rejected
    }
    return fd
}

package func verifyStagedObject(
    dirFD: Int32,
    filename: String,
    expectedSize: UInt64,
    expectedDev: dev_t
) throws -> VerifiedObjectMeta {
    let (fd, metadata) = try openStagedObject(
        dirFD: dirFD, filename: filename, expectedSize: expectedSize, expectedDev: expectedDev
    )
    close(fd)
    return metadata
}

func openStagedObject(
    dirFD: Int32,
    filename: String,
    expectedSize: UInt64,
    expectedDev: dev_t
) throws -> (Int32, VerifiedObjectMeta) {
    guard SpoolLayout.isValidFilename(filename) else { throw Failure.rejected }

    let scanFD = dup(dirFD)
    guard scanFD >= 0 else { throw Failure.rejected }
    guard let dir = fdopendir(scanFD) else {
        close(scanFD)
        throw Failure.rejected
    }
    defer { closedir(dir) }

    var foundTarget = false
    while let entry = readdir(dir) {
        let name = entryName(entry)
        if name == "." || name == ".." { continue }
        if name == filename && !foundTarget {
            foundTarget = true
        } else {
            throw Failure.rejected
        }
    }
    guard foundTarget else { throw Failure.rejected }

    let fileFD = openat(dirFD, filename, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
    guard fileFD >= 0 else { throw Failure.rejected }
    var verified = false
    defer { if !verified { close(fileFD) } }

    var info = stat()
    guard fstat(fileFD, &info) == 0,
          (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == geteuid(),
          info.st_nlink == 1,
          (info.st_mode & 0o777) == 0o400,
          info.st_dev == expectedDev,
          (info.st_flags & forbiddenBSDFlags) == 0,
          info.st_size >= 0,
          UInt64(info.st_size) == expectedSize else {
        throw Failure.rejected
    }

    if info.st_size > 0 {
        var byte: UInt8 = 0
        guard pread(fileFD, &byte, 1, 0) == 1 else {
            throw Failure.rejected
        }
    }

    verified = true
    return (fileFD, VerifiedObjectMeta(
        dev: info.st_dev,
        ino: info.st_ino,
        birth: info.st_birthtimespec,
        size: UInt64(info.st_size)
    ))
}

func entryName(_ entry: UnsafeMutablePointer<dirent>) -> String {
    withUnsafePointer(to: &entry.pointee.d_name) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) {
            String(cString: $0)
        }
    }
}

package func removeChildDirSafely(parentFD: Int32, name: String, expectedDev: dev_t, maxDepth: Int) {
    guard SpoolLayout.isValidFilename(name), maxDepth >= 0 else { return }

    let subFD = openat(parentFD, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard subFD >= 0 else {
        var st = stat()
        if fstatat(parentFD, name, &st, AT_SYMLINK_NOFOLLOW) == 0,
           st.st_uid == geteuid(),
           st.st_dev == expectedDev,
           (st.st_mode & S_IFMT) != S_IFDIR {
            _ = unlinkat(parentFD, name, 0)
        }
        return
    }

    var dirInfo = stat()
    guard fstat(subFD, &dirInfo) == 0,
          (dirInfo.st_mode & S_IFMT) == S_IFDIR,
          dirInfo.st_uid == geteuid(),
          dirInfo.st_dev == expectedDev else {
        close(subFD)
        return
    }

    let scanFD = dup(subFD)
    if scanFD >= 0, let dir = fdopendir(scanFD) {
        while let entry = readdir(dir) {
            let child = entryName(entry)
            if child == "." || child == ".." { continue }
            var st = stat()
            guard fstatat(subFD, child, &st, AT_SYMLINK_NOFOLLOW) == 0,
                  st.st_uid == geteuid(),
                  st.st_dev == expectedDev else {
                continue
            }
            if (st.st_mode & S_IFMT) == S_IFDIR {
                if maxDepth > 0 {
                    removeChildDirSafely(parentFD: subFD, name: child, expectedDev: expectedDev, maxDepth: maxDepth - 1)
                }
            } else {
                _ = unlinkat(subFD, child, 0)
            }
        }
        closedir(dir)
    } else if scanFD >= 0 {
        close(scanFD)
    }
    close(subFD)
    _ = unlinkat(parentFD, name, AT_REMOVEDIR)
}

package enum SpoolStager {
    fileprivate struct FileKey: Hashable {
        let dev: dev_t
        let ino: ino_t
    }

    private enum OpenOutcome {
        case opened(Int32)
        case failed(Int32)
    }

    package struct SourceInput {
        package let path: String
        package let followSymlinks: Bool

        package init(path: String, followSymlinks: Bool = true) {
            self.path = path
            self.followSymlinks = followSymlinks
        }
    }

    package struct OpenedSource {
        package let fd: Int32
        package let filename: String
        package let size: UInt64
        package let operandIndex: Int
        fileprivate let key: FileKey
        fileprivate var isStream = false
    }

    package final class PromiseStagingArea {
        package let batchId: UUID
        package let layout: SpoolLayout
        package let incomingURL: URL
        private let stagingDev: dev_t
        private let incomingDev: dev_t
        private let incomingIno: ino_t
        private let canonicalIncomingPath: String
        private let stateLock = NSLock()
        private var incomingFD: Int32
        private var lockFD: Int32
        private var cleaned = false

        fileprivate init(
            batchId: UUID,
            layout: SpoolLayout,
            incomingURL: URL,
            canonicalIncomingPath: String,
            stagingDev: dev_t,
            incomingDev: dev_t,
            incomingIno: ino_t,
            incomingFD: Int32,
            lockFD: Int32
        ) {
            self.batchId = batchId
            self.layout = layout
            self.incomingURL = incomingURL
            self.canonicalIncomingPath = canonicalIncomingPath
            self.stagingDev = stagingDev
            self.incomingDev = incomingDev
            self.incomingIno = incomingIno
            self.incomingFD = incomingFD
            self.lockFD = lockFD
        }

        deinit {
            cleanup()
        }

        package func verifyPromisedFile(_ url: URL) throws -> String {
            guard url.isFileURL else { throw Failure.rejected }
            if let host = url.host, !host.isEmpty, host.caseInsensitiveCompare("localhost") != .orderedSame {
                throw Failure.rejected
            }
            let filename = url.lastPathComponent
            guard SpoolLayout.isValidFilename(filename) else { throw Failure.rejected }

            // Hold the lock through fstatat so a racing cleanup() cannot close the FD first.
            stateLock.lock()
            defer { stateLock.unlock() }
            let currentIncomingFD = incomingFD
            guard !cleaned, currentIncomingFD >= 0 else { throw Failure.rejected }

            let parentPath = url.deletingLastPathComponent().path
            let parentFD = Darwin.open(parentPath, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            guard parentFD >= 0 else { throw Failure.rejected }
            defer { close(parentFD) }

            var parentInfo = stat()
            guard fstat(parentFD, &parentInfo) == 0,
                  parentInfo.st_dev == incomingDev,
                  parentInfo.st_ino == incomingIno else {
                throw Failure.rejected
            }

            var st = stat()
            let rc = filename.withCString { cName in
                fstatat(currentIncomingFD, cName, &st, AT_SYMLINK_NOFOLLOW)
            }
            guard rc == 0,
                  (st.st_mode & S_IFMT) == S_IFREG,
                  st.st_uid == geteuid(),
                  st.st_dev == stagingDev,
                  st.st_nlink == 1 else {
                throw Failure.rejected
            }

            return canonicalIncomingPath + "/" + filename
        }

        package func cleanup() {
            stateLock.lock()
            if cleaned {
                stateLock.unlock()
                return
            }
            cleaned = true
            let fdIncoming = incomingFD
            let fdLock = lockFD
            incomingFD = -1
            lockFD = -1
            stateLock.unlock()

            if fdIncoming >= 0 { close(fdIncoming) }
            if fdLock >= 0 { close(fdLock) }
            if let (stagingFD, verifiedDev) = try? openVerifiedDir(path: layout.stagingDir) {
                defer { close(stagingFD) }
                removeChildDirSafely(
                    parentFD: stagingFD,
                    name: batchId.uuidString,
                    expectedDev: verifiedDev,
                    maxDepth: 32
                )
            }
        }
    }

    package static func createPromiseStagingArea(layout: SpoolLayout) throws -> PromiseStagingArea {
        try layout.ensureSpoolDirs()
        let (stagingFD, stagingDev) = try openVerifiedDir(path: layout.stagingDir)
        defer { close(stagingFD) }
        guard flock(stagingFD, LOCK_SH) == 0 else { throw Failure.unavailable }

        let batchId = UUID()
        let batchName = batchId.uuidString
        guard batchName.withCString({ mkdirat(stagingFD, $0, 0o700) }) == 0 else {
            throw Failure.unavailable
        }

        var lockFD: Int32 = -1
        var incomingFD: Int32 = -1
        var committed = false
        defer {
            if !committed {
                if incomingFD >= 0 { close(incomingFD) }
                if lockFD >= 0 { close(lockFD) }
                removeChildDirSafely(parentFD: stagingFD, name: batchName, expectedDev: stagingDev, maxDepth: 32)
            }
        }

        let batchFD = try openVerifiedSubdir(parentFD: stagingFD, name: batchName, expectedDev: stagingDev)
        defer { close(batchFD) }

        lockFD = openat(batchFD, ".lock", O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
            throw Failure.unavailable
        }
        guard flock(stagingFD, LOCK_UN) == 0 else { throw Failure.unavailable }

        guard mkdirat(batchFD, "incoming", 0o700) == 0 else {
            throw Failure.unavailable
        }
        incomingFD = try openVerifiedSubdir(parentFD: batchFD, name: "incoming", expectedDev: stagingDev)

        var incomingInfo = stat()
        guard fstat(incomingFD, &incomingInfo) == 0 else {
            throw Failure.unavailable
        }

        var pathBuffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard fcntl(incomingFD, F_GETPATH, &pathBuffer) == 0 else {
            throw Failure.unavailable
        }
        let canonicalPath = String(cString: pathBuffer)
        guard !canonicalPath.isEmpty else {
            throw Failure.unavailable
        }

        committed = true
        return PromiseStagingArea(
            batchId: batchId,
            layout: layout,
            incomingURL: URL(fileURLWithPath: canonicalPath, isDirectory: true),
            canonicalIncomingPath: canonicalPath,
            stagingDev: stagingDev,
            incomingDev: incomingInfo.st_dev,
            incomingIno: incomingInfo.st_ino,
            incomingFD: incomingFD,
            lockFD: lockFD
        )
    }

    package final class PreparedBatch {
        package let batchId: UUID
        package let layout: SpoolLayout
        package let refs: [StagedRef]
        package let operandIndices: [Int]
        private var lockFD: Int32

        fileprivate init(
            batchId: UUID,
            layout: SpoolLayout,
            refs: [StagedRef],
            operandIndices: [Int],
            lockFD: Int32
        ) {
            self.batchId = batchId
            self.layout = layout
            self.refs = refs
            self.operandIndices = operandIndices
            self.lockFD = lockFD
        }

        deinit {
            if lockFD >= 0 {
                close(lockFD)
                lockFD = -1
            }
        }

        package func releaseLockOnly() {
            if lockFD >= 0 {
                close(lockFD)
                lockFD = -1
            }
        }

        package func cleanup() {
            releaseLockOnly()
            if let (stagingFD, stagingDev) = try? openVerifiedDir(path: layout.stagingDir) {
                defer { close(stagingFD) }
                removeChildDirSafely(
                    parentFD: stagingFD,
                    name: batchId.uuidString,
                    expectedDev: stagingDev,
                    maxDepth: 2
                )
            }
        }
    }

    private final class OpenState: @unchecked Sendable {
        private let lock = NSLock()
        private var timedOut = false
        private var outcome: OpenOutcome = .failed(ETIMEDOUT)

        func complete(fd: Int32, err: Int32) -> Bool {
            lock.lock()
            let expired = timedOut
            if !expired {
                outcome = fd >= 0 ? .opened(fd) : .failed(err)
            }
            lock.unlock()
            return expired
        }

        func markTimedOut() -> OpenOutcome {
            lock.lock()
            timedOut = true
            lock.unlock()
            return .failed(ETIMEDOUT)
        }

        func result() -> OpenOutcome {
            lock.lock()
            defer { lock.unlock() }
            return outcome
        }
    }

    private static let openQueue = DispatchQueue(label: "poros.open", qos: .userInitiated, attributes: .concurrent)

    private static func openSourceWithTimeout(
        path: String,
        followSymlinks: Bool,
        timeout: TimeInterval
    ) -> OpenOutcome {
        let state = OpenState()
        let done = DispatchSemaphore(value: 0)
        let flags = O_RDONLY | O_NONBLOCK | O_CLOEXEC | (followSymlinks ? 0 : O_NOFOLLOW)

        openQueue.async {
            let fd = Darwin.open(path, flags)
            let err = fd < 0 ? errno : 0
            if state.complete(fd: fd, err: err) && fd >= 0 {
                close(fd)
            }
            done.signal()
        }

        if done.wait(timeout: .now() + timeout) == .timedOut {
            return state.markTimedOut()
        }
        return state.result()
    }

    package static func openAndValidateSources(
        _ rawPaths: [String],
        cwd: String = FileManager.default.currentDirectoryPath,
        policy: SpoolPolicy = .defaultPolicy
    ) throws -> [OpenedSource] {
        try openAndValidateSources(
            rawPaths.map { SourceInput(path: $0, followSymlinks: true) },
            cwd: cwd,
            policy: policy
        )
    }

    package static func openAndValidateSources(
        _ inputs: [SourceInput],
        cwd: String = FileManager.default.currentDirectoryPath,
        policy: SpoolPolicy = .defaultPolicy
    ) throws -> [OpenedSource] {
        guard !inputs.isEmpty, inputs.count <= policy.maxOperands else {
            throw Failure.rejected
        }

        var opened: [OpenedSource] = []
        var seenKeys = Set<FileKey>()
        var batchBytes: UInt64 = 0

        func closeAll() {
            for item in opened { close(item.fd) }
        }

        do {
            for (index, input) in inputs.enumerated() {
                let raw = input.path
                guard !raw.isEmpty, !raw.utf8.contains(0) else {
                    throw PathFailure(failure: .rejected, index: index)
                }
                let absPath = raw.hasPrefix("/") ? raw : (cwd + "/" + raw)
                guard absPath.utf8.count < Int(PATH_MAX) else {
                    throw PathFailure(failure: .rejected, index: index)
                }

                let fd: Int32
                switch openSourceWithTimeout(
                    path: absPath,
                    followSymlinks: input.followSymlinks,
                    timeout: policy.openTimeout
                ) {
                case .opened(let openedFD):
                    fd = openedFD
                case .failed(let err):
                    if err == ETIMEDOUT {
                        throw PathFailure(failure: .denied, index: index, timedOut: true)
                    }
                    if err == ELOOP && !input.followSymlinks {
                        throw PathFailure(failure: .rejected, index: index)
                    }
                    let failure: Failure = (err == ENOENT || err == ENOTDIR) ? .missing : .denied
                    throw PathFailure(failure: failure, index: index)
                }

                var st = stat()
                guard fstat(fd, &st) == 0 else {
                    close(fd)
                    throw PathFailure(failure: .denied, index: index)
                }

                guard (st.st_mode & S_IFMT) == S_IFREG else {
                    close(fd)
                    throw PathFailure(failure: .rejected, index: index)
                }

                var fs = statfs()
                guard fstatfs(fd, &fs) == 0, (fs.f_flags & UInt32(MNT_LOCAL)) != 0 else {
                    close(fd)
                    throw PathFailure(failure: .rejected, index: index)
                }

                let filename = String(absPath.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
                guard SpoolLayout.isValidFilename(filename), st.st_size >= 0 else {
                    close(fd)
                    throw PathFailure(failure: .rejected, index: index)
                }

                let key = FileKey(dev: st.st_dev, ino: st.st_ino)
                if !seenKeys.insert(key).inserted {
                    close(fd)
                    continue
                }

                guard opened.count < policy.maxBatchEntries else {
                    close(fd)
                    throw PathFailure(failure: .rejected, index: index)
                }

                let size = UInt64(st.st_size)
                let (nextTotal, overflow) = batchBytes.addingReportingOverflow(size)
                guard !overflow, nextTotal <= policy.maxTotalBytes else {
                    close(fd)
                    throw PathFailure(failure: .rejected, index: index)
                }
                batchBytes = nextTotal

                opened.append(OpenedSource(
                    fd: fd,
                    filename: filename,
                    size: size,
                    operandIndex: index,
                    key: key
                ))
            }
            return opened
        } catch {
            closeAll()
            throw error
        }
    }

    package static func stageBatch(
        sources: [OpenedSource],
        layout: SpoolLayout,
        policy: SpoolPolicy = .defaultPolicy,
        forceCopy: Bool = false
    ) throws -> PreparedBatch {
        defer {
            for src in sources { close(src.fd) }
        }
        guard !sources.isEmpty, sources.count <= policy.maxBatchEntries else {
            throw Failure.rejected
        }

        try layout.ensureSpoolDirs()
        let (stagingFD, stagingDev) = try openVerifiedDir(path: layout.stagingDir)
        defer { close(stagingFD) }
        guard flock(stagingFD, LOCK_SH) == 0 else { throw Failure.unavailable }

        let batchId = UUID()
        let batchName = batchId.uuidString
        let mkdirRC = batchName.withCString { mkdirat(stagingFD, $0, 0o700) }
        guard mkdirRC == 0 else { throw Failure.unavailable }

        var lockFD: Int32 = -1
        var committed = false
        defer {
            if !committed {
                if lockFD >= 0 {
                    close(lockFD)
                    lockFD = -1
                }
                removeChildDirSafely(parentFD: stagingFD, name: batchName, expectedDev: stagingDev, maxDepth: 2)
            }
        }

        let batchFD = try openVerifiedSubdir(parentFD: stagingFD, name: batchName, expectedDev: stagingDev)
        defer { close(batchFD) }

        lockFD = openat(batchFD, ".lock", O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
            throw Failure.unavailable
        }
        guard flock(stagingFD, LOCK_UN) == 0 else { throw Failure.unavailable }

        var refs: [StagedRef] = []
        var operandIndices: [Int] = []
        var stagedBytes: UInt64 = 0

        for src in sources {
            let objId = UUID()
            let objName = objId.uuidString
            let objMkdirRC = objName.withCString { mkdirat(batchFD, $0, 0o700) }
            guard objMkdirRC == 0 else { throw Failure.unavailable }

            let objDirFD = try openVerifiedSubdir(parentFD: batchFD, name: objName, expectedDev: stagingDev)
            defer { close(objDirFD) }

            let method: StageMethod
            if forceCopy || src.isStream {
                method = .copy
                try descriptorCopy(
                    srcFD: src.fd,
                    isStream: src.isStream,
                    dstDirFD: objDirFD,
                    filename: src.filename,
                    expectedSize: src.size,
                    operandIndex: src.operandIndex,
                    maxCopyBytes: policy.maxCopyBytes
                )
            } else {
                let rc = src.filename.withCString { cName in
                    fclonefileat(src.fd, objDirFD, cName, cloneFlags)
                }
                if rc == 0 {
                    method = .clone
                } else {
                    let cloneErr = errno
                    if cloneErr == EXDEV || cloneErr == ENOTSUP || cloneErr == EOPNOTSUPP {
                        method = .copy
                        try descriptorCopy(
                            srcFD: src.fd,
                            dstDirFD: objDirFD,
                            filename: src.filename,
                            expectedSize: src.size,
                            operandIndex: src.operandIndex,
                            maxCopyBytes: policy.maxCopyBytes
                        )
                    } else if cloneErr == EACCES || cloneErr == EPERM {
                        throw PathFailure(failure: .denied, index: src.operandIndex)
                    } else {
                        throw PathFailure(failure: .rejected, index: src.operandIndex)
                    }
                }
            }

            let actualSize = try hardenStagedFile(
                objDirFD: objDirFD,
                filename: src.filename,
                expectedDev: stagingDev,
                operandIndex: src.operandIndex
            )

            let (nextTotal, overflow) = stagedBytes.addingReportingOverflow(actualSize)
            guard !overflow, nextTotal <= policy.maxTotalBytes else {
                throw PathFailure(failure: .rejected, index: src.operandIndex)
            }
            stagedBytes = nextTotal

            refs.append(StagedRef(objectId: objId, filename: src.filename, size: actualSize, method: method))
            operandIndices.append(src.operandIndex)
        }

        committed = true
        return PreparedBatch(
            batchId: batchId,
            layout: layout,
            refs: refs,
            operandIndices: operandIndices,
            lockFD: lockFD
        )
    }

    /// Stages everything readable from `input` as one entry, then closes `input`.
    package static func stageStream(
        _ input: Int32,
        filename: String,
        layout: SpoolLayout,
        policy: SpoolPolicy = .defaultPolicy
    ) throws -> PreparedBatch {
        // The size is unknown until EOF, so descriptorCopy enforces the cap while reading.
        let source = OpenedSource(
            fd: input, filename: filename, size: 0, operandIndex: 0, key: FileKey(dev: 0, ino: 0), isStream: true
        )
        let batch = try stageBatch(sources: [source], layout: layout, policy: policy)
        guard batch.refs[0].size > 0 else {
            batch.cleanup()
            throw PathFailure(failure: .rejected, index: 0)
        }
        return batch
    }

    private static func descriptorCopy(
        srcFD: Int32,
        isStream: Bool = false,
        dstDirFD: Int32,
        filename: String,
        expectedSize: UInt64,
        operandIndex: Int,
        maxCopyBytes: UInt64
    ) throws {
        guard expectedSize <= maxCopyBytes else {
            throw PathFailure(failure: .rejected, index: operandIndex)
        }

        let dstFD = filename.withCString { cName in
            openat(dstDirFD, cName, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        }
        guard dstFD >= 0 else {
            let err = errno
            if err == ENOSPC || err == EDQUOT {
                throw PathFailure(failure: .rejected, index: operandIndex)
            }
            throw Failure.unavailable
        }

        var succeeded = false
        defer {
            close(dstFD)
            if !succeeded {
                _ = filename.withCString { unlinkat(dstDirFD, $0, 0) }
            }
        }

        let chunkSize = 256 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)
        var offset: off_t = 0
        var totalWritten: UInt64 = 0

        while true {
            let n = buffer.withUnsafeMutableBytes { ptr -> Int in
                // Pipes cannot use pread. Files must, because /dev/fd/N shares the caller's offset.
                isStream
                    ? read(srcFD, ptr.baseAddress!, chunkSize)
                    : pread(srcFD, ptr.baseAddress!, chunkSize, offset)
            }
            if n < 0 {
                if errno == EINTR { continue }
                throw PathFailure(failure: .denied, index: operandIndex)
            }
            if n == 0 { break }
            offset += off_t(n)
            let (nextWritten, overflow) = totalWritten.addingReportingOverflow(UInt64(n))
            guard !overflow, nextWritten <= maxCopyBytes else {
                throw PathFailure(failure: .rejected, index: operandIndex)
            }
            totalWritten = nextWritten

            var written = 0
            while written < n {
                let w = buffer.withUnsafeBytes { ptr -> Int in
                    Darwin.write(dstFD, ptr.baseAddress! + written, n - written)
                }
                if w < 0 {
                    if errno == EINTR { continue }
                    let err = errno
                    if err == ENOSPC || err == EDQUOT {
                        throw PathFailure(failure: .rejected, index: operandIndex)
                    }
                    throw Failure.unavailable
                }
                written += w
            }
        }

        copyQuarantineXattr(from: srcFD, to: dstFD)
        succeeded = true
    }

    private static func copyQuarantineXattr(from srcFD: Int32, to dstFD: Int32) {
        let len = fgetxattr(srcFD, SpoolPolicy.quarantineXattr, nil, 0, 0, 0)
        guard len > 0, len <= 64 * 1024 else { return }
        var buf = [UInt8](repeating: 0, count: len)
        let readLen = fgetxattr(srcFD, SpoolPolicy.quarantineXattr, &buf, buf.count, 0, 0)
        guard readLen > 0 else { return }
        _ = fsetxattr(dstFD, SpoolPolicy.quarantineXattr, buf, readLen, 0, 0)
    }

    private static func stripNonQuarantineXattrs(fd: Int32) {
        _ = fremovexattr(fd, SpoolPolicy.resourceForkXattr, 0)
        let listLen = flistxattr(fd, nil, 0, 0)
        guard listLen > 0 else { return }
        var buf = [CChar](repeating: 0, count: listLen)
        let actual = flistxattr(fd, &buf, buf.count, 0)
        guard actual > 0 else { return }

        var idx = 0
        while idx < actual {
            let name = buf.withUnsafeBufferPointer { ptr in
                String(cString: ptr.baseAddress! + idx)
            }
            if !name.isEmpty && name != SpoolPolicy.quarantineXattr {
                _ = fremovexattr(fd, name, 0)
            }
            idx += name.utf8.count + 1
        }
    }

    private static func hardenStagedFile(
        objDirFD: Int32,
        filename: String,
        expectedDev: dev_t,
        operandIndex: Int
    ) throws -> UInt64 {
        let dstFD = filename.withCString { cName in
            openat(objDirFD, cName, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        }
        guard dstFD >= 0 else { throw PathFailure(failure: .rejected, index: operandIndex) }
        defer { close(dstFD) }

        var st = stat()
        guard fstat(dstFD, &st) == 0,
              (st.st_mode & S_IFMT) == S_IFREG,
              st.st_uid == geteuid(),
              st.st_nlink == 1,
              st.st_dev == expectedDev else {
            throw PathFailure(failure: .rejected, index: operandIndex)
        }

        // Clear BSD flags (such as UF_IMMUTABLE / UF_APPEND copied by clone) before xattr/mode updates.
        _ = fchflags(dstFD, 0)
        _ = fchmod(dstFD, 0o600)
        stripNonQuarantineXattrs(fd: dstFD)
        guard fchmod(dstFD, 0o400) == 0 else {
            throw Failure.unavailable
        }

        var hardened = stat()
        guard fstat(dstFD, &hardened) == 0,
              (hardened.st_flags & forbiddenBSDFlags) == 0,
              hardened.st_size >= 0 else {
            throw PathFailure(failure: .rejected, index: operandIndex)
        }
        return UInt64(hardened.st_size)
    }
}
