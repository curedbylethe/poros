import Darwin
import Foundation

enum SpoolFailure: Int32, Error, Codable {
    case usage = 2
    case missing = 3
    case denied = 4
    case unavailable = 5
    case incompatible = 6
    case rejected = 7
    case unknown = 8

    var message: String {
        switch self {
        case .usage: return "Invalid arguments."
        case .missing: return "Path or object does not exist."
        case .denied: return "Cannot access path."
        case .unavailable: return "SpoolProbe service unavailable or unsafe endpoint."
        case .incompatible: return "Incompatible SpoolProbe protocol."
        case .rejected: return "Invalid request, unsupported type, quota exceeded, or unsafe staged object."
        case .unknown: return "Reply lost or invalid. Check status/list before retrying."
        }
    }
}

enum SpoolServiceError: String, Error {
    case starting = "Service starting or readiness timed out."
    case busy = "Service busy."
    case unsafe = "Unsafe endpoint or unexpected running application."
    case launch = "Cannot launch adjacent SpoolProbe.app."
}

enum SpoolOp: String, Codable {
    case add, list, remove, clear, status, show, hide, gc, debugDragStart, debugDragEnd
}

struct StagedRef: Codable, Equatable {
    let objectId: UUID
    let filename: String
    let size: UInt64
    let method: String // "clone" or "copy"
}

struct SpoolRequest: Codable {
    let v: Int
    let op: SpoolOp
    let token: UUID
    let batchId: UUID?
    let objects: [StagedRef]?
    let id: UUID?

    static let limit = 128 * 1024

    init(op: SpoolOp, batchId: UUID? = nil, objects: [StagedRef]? = nil, id: UUID? = nil) {
        self.v = 1
        self.op = op
        self.token = UUID()
        self.batchId = batchId
        self.objects = objects
        self.id = id
    }

    func validate() throws {
        guard v == 1 else { throw SpoolFailure.incompatible }
        switch op {
        case .add:
            guard batchId != nil, let objects, !objects.isEmpty, objects.count <= 20 else {
                throw SpoolFailure.rejected
            }
            for obj in objects {
                guard validateFilename(obj.filename),
                      obj.method == "clone" || obj.method == "copy" else {
                    throw SpoolFailure.rejected
                }
            }
        case .remove, .debugDragStart, .debugDragEnd:
            guard id != nil, batchId == nil, objects == nil else { throw SpoolFailure.usage }
        case .list, .clear, .status, .show, .hide, .gc:
            guard id == nil, batchId == nil, objects == nil else { throw SpoolFailure.usage }
        }
    }
}

struct SpoolReply: Codable {
    var v: Int = 1
    var token: UUID?
    var busy: Bool?
    var failedIndex: Int?
    var error: SpoolFailure?
    var running: Bool = true
    var ids: [UUID] = []
    var filenames: [String] = []
    var stagedPaths: [String] = []
    var methods: [String] = []
    var sizes: [UInt64] = []
    var count: Int = 0
    var activeBytes: UInt64 = 0
    var retiredCount: Int = 0
    var retiredBytes: UInt64 = 0
    var physicalObjectDirs: Int = 0
}

struct SpoolPaths {
    let root: String
    let ipcPath: String
    let spoolDir: String
    let stagingDir: String
    let objectsDir: String
    let logPath: String

    init() throws {
        let base: String
        if let override = ProcessInfo.processInfo.environment["POROS_SPOOL_PROBE_ROOT"], !override.isEmpty {
            base = override
        } else {
            var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
            let count = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
            guard count > 0 && count <= buffer.count else { throw SpoolFailure.unavailable }
            let tempDir = String(cString: buffer)
            base = tempDir.hasSuffix("/") ? tempDir + "poros-spool-probe" : tempDir + "/poros-spool-probe"
        }
        root = base
        ipcPath = root + "/ipc"
        spoolDir = root + "/spool"
        stagingDir = spoolDir + "/staging"
        objectsDir = spoolDir + "/objects"
        logPath = root + "/gui.log"

        guard ipcPath.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path) else {
            throw SpoolFailure.unavailable
        }
    }

    func ensureLayout() throws {
        try ensurePrivateDir(root)
        try ensurePrivateDir(spoolDir)
        try ensurePrivateDir(stagingDir)
        try ensurePrivateDir(objectsDir)
    }
}

func ensurePrivateDir(_ path: String) throws {
    if mkdir(path, 0o700) != 0 && errno != EEXIST {
        throw SpoolFailure.unavailable
    }
    var info = stat()
    guard lstat(path, &info) == 0,
          info.st_uid == geteuid(),
          (info.st_mode & (S_IFMT | 0o777)) == (S_IFDIR | 0o700) else {
        throw SpoolServiceError.unsafe
    }
}

func validateFilename(_ name: String) -> Bool {
    guard !name.isEmpty,
          name != ".",
          name != "..",
          !name.contains("/"),
          !name.utf8.contains(0),
          name.utf8.count <= 255 else {
        return false
    }
    return true
}

func openVerifiedDir(path: String, expectedDev: dev_t? = nil) throws -> (fd: Int32, dev: dev_t) {
    let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { throw SpoolFailure.unavailable }
    var info = stat()
    guard fstat(fd, &info) == 0,
          (info.st_mode & S_IFMT) == S_IFDIR,
          info.st_uid == geteuid(),
          (info.st_mode & 0o777) == 0o700 else {
        close(fd)
        throw SpoolFailure.rejected
    }
    if let expectedDev, info.st_dev != expectedDev {
        close(fd)
        throw SpoolFailure.rejected
    }
    return (fd, info.st_dev)
}

func openVerifiedSubdir(parentFD: Int32, name: String, expectedDev: dev_t) throws -> Int32 {
    guard validateFilename(name) else { throw SpoolFailure.rejected }
    let fd = openat(parentFD, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { throw SpoolFailure.rejected }
    var info = stat()
    guard fstat(fd, &info) == 0,
          (info.st_mode & S_IFMT) == S_IFDIR,
          info.st_uid == geteuid(),
          (info.st_mode & 0o777) == 0o700,
          info.st_dev == expectedDev else {
        close(fd)
        throw SpoolFailure.rejected
    }
    return fd
}

struct VerifiedObjectMeta {
    let dev: dev_t
    let ino: ino_t
    let birth: timespec
    let size: UInt64
}

func verifyStagedObject(dirFD: Int32, filename: String, expectedSize: UInt64, expectedDev: dev_t) throws -> VerifiedObjectMeta {
    guard validateFilename(filename) else { throw SpoolFailure.rejected }

    // Ensure directory contains strictly [".", "..", filename] (no extra siblings/symlinks).
    let scanFD = dup(dirFD)
    guard scanFD >= 0 else { throw SpoolFailure.rejected }
    guard let dir = fdopendir(scanFD) else {
        close(scanFD)
        throw SpoolFailure.rejected
    }
    defer { closedir(dir) }

    var foundTarget = false
    while let entry = readdir(dir) {
        let name = withUnsafePointer(to: &entry.pointee.d_name) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) {
                String(cString: $0)
            }
        }
        if name == "." || name == ".." { continue }
        if name == filename && !foundTarget {
            foundTarget = true
        } else {
            throw SpoolFailure.rejected
        }
    }
    guard foundTarget else { throw SpoolFailure.rejected }

    let fileFD = openat(dirFD, filename, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
    guard fileFD >= 0 else { throw SpoolFailure.rejected }
    defer { close(fileFD) }

    var info = stat()
    guard fstat(fileFD, &info) == 0,
          (info.st_mode & S_IFMT) == S_IFREG,
          info.st_uid == geteuid(),
          info.st_nlink == 1,
          (info.st_mode & 0o777) == 0o400,
          info.st_dev == expectedDev,
          info.st_size >= 0,
          UInt64(info.st_size) == expectedSize else {
        throw SpoolFailure.rejected
    }

    if info.st_size > 0 {
        var byte: UInt8 = 0
        guard pread(fileFD, &byte, 1, 0) == 1 else {
            throw SpoolFailure.rejected
        }
    }

    return VerifiedObjectMeta(
        dev: info.st_dev,
        ino: info.st_ino,
        birth: info.st_birthtimespec,
        size: UInt64(info.st_size)
    )
}

func removeDirTreeSafely(parentFD: Int32, name: String) {
    guard validateFilename(name) else { return }
    let subFD = openat(parentFD, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    if subFD >= 0 {
        let scanFD = dup(subFD)
        if scanFD >= 0, let dir = fdopendir(scanFD) {
            while let entry = readdir(dir) {
                let child = withUnsafePointer(to: &entry.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) {
                        String(cString: $0)
                    }
                }
                if child == "." || child == ".." { continue }
                var st = stat()
                if fstatat(subFD, child, &st, AT_SYMLINK_NOFOLLOW) == 0 && (st.st_mode & S_IFMT) == S_IFDIR {
                    removeDirTreeSafely(parentFD: subFD, name: child)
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
    } else {
        _ = unlinkat(parentFD, name, 0)
    }
}

func removeDirTreeByPath(_ path: String) {
    let url = URL(fileURLWithPath: path)
    let parentPath = url.deletingLastPathComponent().path
    let name = url.lastPathComponent
    guard validateFilename(name) else { return }
    let parentFD = open(parentPath, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard parentFD >= 0 else { return }
    defer { close(parentFD) }
    removeDirTreeSafely(parentFD: parentFD, name: name)
}

// MARK: - IPC Transport (modeled on Sources/PorosCore/Socket.swift)

private func requireIPC(_ condition: Bool) throws {
    guard condition else { throw SpoolFailure.unavailable }
}

struct SpoolEndpoint {
    let paths: SpoolPaths

    init(paths: SpoolPaths? = nil) throws {
        self.paths = try paths ?? SpoolPaths()
        try self.paths.ensureLayout()
    }

    func lock(_ suffix: String = ".lock") throws -> Int32? {
        let fd = open(paths.ipcPath + suffix, O_NONBLOCK | O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw SpoolServiceError.unsafe }
        var info = stat()
        guard fstat(fd, &info) == 0,
              info.st_uid == geteuid(),
              info.st_nlink == 1,
              (info.st_mode & (S_IFMT | 0o777)) == (S_IFREG | 0o600) else {
            close(fd)
            throw SpoolServiceError.unsafe
        }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { return fd }
        let busy = errno == EWOULDBLOCK
        close(fd)
        try requireIPC(busy)
        return nil
    }

    func address(_ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: paths.ipcPath.utf8) }
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    func socketExists() throws -> Bool {
        var info = stat()
        if lstat(paths.ipcPath, &info) != 0 {
            try requireIPC(errno == ENOENT)
            return false
        }
        guard info.st_uid == geteuid(),
              (info.st_mode & S_IFMT) == S_IFSOCK,
              (info.st_mode & 0o077) == 0 else {
            throw SpoolServiceError.unsafe
        }
        return true
    }

    func connectIfPresent() throws -> Int32? {
        guard try socketExists() else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        try requireIPC(fd >= 0)
        if fcntl(fd, F_SETFL, O_NONBLOCK) == 0 && address({ connect(fd, $0, $1) }) == 0 {
            return fd
        }
        let busy = errno == EAGAIN || errno == EINPROGRESS || errno == ENOBUFS
        let absent = errno == ECONNREFUSED || errno == ENOENT
        close(fd)
        if busy { throw SpoolServiceError.busy }
        try requireIPC(absent)
        return nil
    }

    func send(
        _ request: SpoolRequest,
        verify: (Int32) throws -> Void = { _ in },
        launch: () throws -> Void
    ) throws -> SpoolReply {
        try request.validate()
        let bytes = try frameSpool(request)
        let deadline = ProcessInfo.processInfo.systemUptime + 6
        var launchLock: Int32?
        defer { if let launchLock { close(launchLock) } }

        repeat {
            if let fd = try connectIfPresent() {
                defer { close(fd) }
                let channel = try SpoolChannel(fd)
                try verify(fd)
                let reply: SpoolReply
                do {
                    try channel.write(bytes)
                    reply = try channel.read()
                } catch SpoolFailure.incompatible {
                    throw SpoolFailure.incompatible
                } catch {
                    throw SpoolFailure.unknown
                }
                guard reply.v == request.v else { throw SpoolFailure.incompatible }
                if reply.error == .incompatible { throw SpoolFailure.incompatible }
                if reply.busy == true { throw SpoolServiceError.busy }
                guard reply.token == request.token else { throw SpoolFailure.unknown }
                if let error = reply.error {
                    throw error
                }
                return reply
            }
            if launchLock == nil, let starter = try lock(".launch") {
                launchLock = starter
                if let owner = try lock() {
                    close(owner)
                    switch request.op {
                    case .add, .show:
                        try launch()
                    case .remove, .debugDragStart, .debugDragEnd:
                        throw SpoolFailure.missing
                    default:
                        return SpoolReply(running: false)
                    }
                } else {
                    close(starter)
                    launchLock = nil
                }
            }
            Thread.sleep(forTimeInterval: 0.05)
        } while ProcessInfo.processInfo.systemUptime < deadline

        throw SpoolServiceError.starting
    }
}

private struct SpoolVersion: Decodable { let v: Int }

func frameSpool<T: Encodable>(_ value: T) throws -> Data {
    let bytes = try JSONEncoder().encode(value)
    guard bytes.count <= SpoolRequest.limit else { throw SpoolFailure.rejected }
    var length = UInt32(bytes.count).bigEndian
    return Data(bytes: &length, count: 4) + bytes
}

struct SpoolChannel {
    let fd: Int32
    init(_ fd: Int32) throws {
        self.fd = fd
        var uid: uid_t = 0
        var gid: gid_t = 0
        var one: Int32 = 1
        try requireIPC(
            getpeereid(fd, &uid, &gid) == 0 && uid == geteuid()
                && setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4) == 0
                && fcntl(fd, F_SETFL, O_NONBLOCK) == 0
        )
    }

    private func transfer(_ buffer: UnsafeRawBufferPointer, writing: Bool, deadline: Double = ProcessInfo.processInfo.systemUptime + 4) throws {
        var offset = 0
        var event = pollfd(fd: fd, events: Int16(writing ? POLLOUT : POLLIN), revents: 0)
        while offset < buffer.count {
            let remaining = Int32((deadline - ProcessInfo.processInfo.systemUptime) * 1000)
            try requireIPC(remaining > 0)
            let ready = poll(&event, 1, remaining)
            if ready < 0 && errno == EINTR { continue }
            try requireIPC(ready > 0)
            let pointer = buffer.baseAddress! + offset
            let count = writing
                ? Darwin.write(fd, pointer, buffer.count - offset)
                : Darwin.read(fd, UnsafeMutableRawPointer(mutating: pointer), buffer.count - offset)
            if count < 0 && (errno == EAGAIN || errno == EINTR) { continue }
            try requireIPC(count > 0)
            offset += count
        }
    }

    func write(_ data: Data) throws {
        try data.withUnsafeBytes { try transfer($0, writing: true) }
    }

    func read<T: Decodable>() throws -> T {
        let deadline = ProcessInfo.processInfo.systemUptime + 4
        var length: UInt32 = 0
        try withUnsafeMutableBytes(of: &length) { try transfer(.init($0), writing: false, deadline: deadline) }
        guard (1...SpoolRequest.limit).contains(Int(length.bigEndian)) else { throw SpoolFailure.rejected }
        var body = Data(count: Int(length.bigEndian))
        try body.withUnsafeMutableBytes { try transfer(.init($0), writing: false, deadline: deadline) }
        guard String(data: body, encoding: .utf8) != nil, !body.contains(0) else { throw SpoolFailure.rejected }
        let decoder = JSONDecoder()
        guard try decoder.decode(SpoolVersion.self, from: body).v == 1 else { throw SpoolFailure.incompatible }
        return try decoder.decode(T.self, from: body)
    }
}

final class SpoolListener {
    private let source: DispatchSourceRead

    init(endpoint: SpoolEndpoint, onAccept: ((Int32, SpoolRequest) -> Bool)? = nil, handle: @escaping (SpoolRequest) throws -> SpoolReply) throws {
        guard let owner = try endpoint.lock() else { throw SpoolFailure.unavailable }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        do {
            try requireIPC(fd >= 0 && fcntl(fd, F_SETFL, O_NONBLOCK) == 0)
            if let live = try endpoint.connectIfPresent() {
                close(live)
                throw SpoolFailure.unavailable
            }
            if try endpoint.socketExists() { try requireIPC(unlink(endpoint.paths.ipcPath) == 0) }
            try requireIPC(
                endpoint.address { Darwin.bind(fd, $0, $1) } == 0
                    && chmod(endpoint.paths.ipcPath, 0o600) == 0
                    && listen(fd, 16) == 0
            )
        } catch {
            close(fd)
            close(owner)
            throw error
        }

        let slots = DispatchSemaphore(value: 8)
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "poros.spool.accept"))
        source.setEventHandler {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            guard slots.wait(timeout: .now()) == .success else {
                defer { close(client) }
                if let channel = try? SpoolChannel(client) {
                    try? channel.write(frameSpool(SpoolReply(busy: true)))
                }
                return
            }
            DispatchQueue.global().async {
                defer { close(client); slots.signal() }
                guard let channel = try? SpoolChannel(client) else { return }
                var reply: SpoolReply
                var token: UUID?
                var dropReply = false
                do {
                    let request: SpoolRequest = try channel.read()
                    token = request.token
                    try request.validate()
                    reply = try handle(request)
                    if let onAccept {
                        dropReply = onAccept(client, request)
                    }
                } catch let failure as SpoolFailure {
                    reply = SpoolReply(error: failure)
                } catch {
                    reply = SpoolReply(error: .rejected)
                }
                if dropReply { return }
                reply.token = token
                try? channel.write(frameSpool(reply))
            }
        }
        source.setCancelHandler {
            close(fd)
            if (try? endpoint.socketExists()) == true { _ = unlink(endpoint.paths.ipcPath) }
            close(owner)
        }
        source.resume()
    }

    deinit { source.cancel() }
}
