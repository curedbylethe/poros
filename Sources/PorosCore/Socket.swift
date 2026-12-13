import Foundation

private func require(_ condition: Bool) throws {
    guard condition else { throw Failure.unavailable }
}

package struct Endpoint {
    let path: String

    package init() throws {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let count = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
        try require(count > 0 && count <= buffer.count)
        try self.init(directory: String(cString: buffer) + "poros")
    }

    init(directory: String) throws {
        try require(mkdir(directory, 0o700) == 0 || errno == EEXIST)
        var info = stat()
        guard lstat(directory, &info) == 0 && info.st_uid == geteuid()
            && info.st_mode & (S_IFMT | 0o777) == S_IFDIR | 0o700 else { throw ServiceError.unsafe }
        path = directory + "/ipc"
        try require(path.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path))
    }

    func lock(_ suffix: String = ".lock") throws -> Int32? {
        let fd = open(path + suffix, O_NONBLOCK | O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw ServiceError.unsafe }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == geteuid(), info.st_nlink == 1,
              info.st_mode & (S_IFMT | 0o777) == S_IFREG | 0o600 else {
            close(fd)
            throw ServiceError.unsafe
        }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { return fd }
        let busy = errno == EWOULDBLOCK
        close(fd)
        try require(busy)
        return nil
    }

    func address(_ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: path.utf8) }
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    func socketExists() throws -> Bool {
        var info = stat()
        if lstat(path, &info) != 0 {
            try require(errno == ENOENT)
            return false
        }
        guard info.st_uid == geteuid() && info.st_mode & S_IFMT == S_IFSOCK
            && info.st_mode & 0o077 == 0 else { throw ServiceError.unsafe }
        return true
    }

    func connectIfPresent() throws -> Int32? {
        guard try socketExists() else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        try require(fd >= 0)
        if fcntl(fd, F_SETFL, O_NONBLOCK) == 0 && address({ connect(fd, $0, $1) }) == 0 { return fd }
        let busy = errno == EAGAIN || errno == EINPROGRESS || errno == ENOBUFS
        let absent = errno == ECONNREFUSED || errno == ENOENT
        close(fd)
        if busy { throw ServiceError.busy }
        try require(absent)
        return nil
    }

    package func send(_ request: Request, verify: (Int32) throws -> Void = { _ in },
                      launch: () throws -> Void) throws -> Reply {
        try request.validate()
        let bytes = try frame(request)
        let deadline = ProcessInfo.processInfo.systemUptime + 6
        var launchLock: Int32?
        defer { if let launchLock { close(launchLock) } }
        repeat {
            if let fd = try connectIfPresent() {
                defer { close(fd) }
                let channel = try Channel(fd)
                try verify(fd)
                let reply: Reply
                do {
                    try channel.write(bytes)
                    reply = try channel.read()
                } catch Failure.incompatible { throw Failure.incompatible }
                catch { throw Failure.unknown }
                guard reply.v == request.v else { throw Failure.incompatible }
                if reply.error == .incompatible { throw Failure.incompatible }
                if reply.busy == true { throw ServiceError.busy }
                guard reply.token == request.token else { throw Failure.unknown }
                if let error = reply.error {
                    if let index = reply.failedIndex, request.paths.indices.contains(index) {
                        throw PathFailure(failure: error, index: index)
                    }
                    throw error
                }
                guard reply.paths.count == reply.ids.count, reply.paths.count <= 20,
                      (0...20).contains(reply.count) else { throw Failure.unknown }
                return reply
            }
            if launchLock == nil, let starter = try lock(".launch") {
                launchLock = starter
                if let owner = try lock() {
                    close(owner)
                    switch request.op {
                    case .add, .show: try launch()
                    case .remove: throw Failure.missing
                    default: return Reply(running: false)
                    }
                } else {
                    close(starter)
                    launchLock = nil
                }
            }
            Thread.sleep(forTimeInterval: 0.05)
        } while ProcessInfo.processInfo.systemUptime < deadline
        throw ServiceError.starting
    }
}

private struct Version: Decodable { let v: Int }

private func frame<T: Encodable>(_ value: T) throws -> Data {
    let bytes = try JSONEncoder().encode(value)
    guard bytes.count <= Request.limit else { throw Failure.rejected }
    var length = UInt32(bytes.count).bigEndian
    return Data(bytes: &length, count: 4) + bytes
}

struct Channel {
    let fd: Int32
    init(_ fd: Int32) throws {
        self.fd = fd
        var uid: uid_t = 0
        var gid: gid_t = 0
        var one: Int32 = 1
        try require(getpeereid(fd, &uid, &gid) == 0 && uid == geteuid()
            && setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4) == 0
            && fcntl(fd, F_SETFL, O_NONBLOCK) == 0)
    }

    private func transfer(_ buffer: UnsafeRawBufferPointer, writing: Bool, deadline: Double = ProcessInfo.processInfo.systemUptime + 4) throws {
        var offset = 0
        var event = pollfd(fd: fd, events: Int16(writing ? POLLOUT : POLLIN), revents: 0)
        while offset < buffer.count {
            let remaining = Int32((deadline - ProcessInfo.processInfo.systemUptime) * 1000)
            try require(remaining > 0)
            let ready = poll(&event, 1, remaining)
            if ready < 0 && errno == EINTR { continue }
            try require(ready > 0)
            let pointer = buffer.baseAddress! + offset
            let count = writing ? Darwin.write(fd, pointer, buffer.count - offset)
                : Darwin.read(fd, UnsafeMutableRawPointer(mutating: pointer), buffer.count - offset)
            if count < 0 && (errno == EAGAIN || errno == EINTR) { continue }
            try require(count > 0)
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
        guard (1...Request.limit).contains(Int(length.bigEndian)) else { throw Failure.rejected }
        var body = Data(count: Int(length.bigEndian))
        try body.withUnsafeMutableBytes { try transfer(.init($0), writing: false, deadline: deadline) }
        guard String(data: body, encoding: .utf8) != nil, !body.contains(0) else { throw Failure.rejected }
        let decoder = JSONDecoder()
        guard try decoder.decode(Version.self, from: body).v == 2 else { throw Failure.incompatible }
        return try decoder.decode(T.self, from: body)
    }
}

package final class Listener {
    private let source: DispatchSourceRead

    package init(endpoint: Endpoint, handle: @escaping (Request) throws -> Reply) throws {
        guard let owner = try endpoint.lock() else { throw Failure.unavailable }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        do {
            try require(fd >= 0 && fcntl(fd, F_SETFL, O_NONBLOCK) == 0)
            if let live = try endpoint.connectIfPresent() {
                close(live)
                throw Failure.unavailable
            }
            if try endpoint.socketExists() { try require(unlink(endpoint.path) == 0) }
            try require(endpoint.address { bind(fd, $0, $1) } == 0
                && chmod(endpoint.path, 0o600) == 0 && listen(fd, 16) == 0)
        } catch {
            close(fd)
            close(owner)
            throw error
        }

        let slots = DispatchSemaphore(value: 8)
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "poros.accept"))
        source.setEventHandler {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            guard slots.wait(timeout: .now()) == .success else {
                // Refuse without consuming a request or queuing more workers.
                defer { close(client) }
                if let channel = try? Channel(client) {
                    try? channel.write(frame(Reply(busy: true)))
                }
                return
            }
            DispatchQueue.global().async {
                defer { close(client); slots.signal() }
                guard let channel = try? Channel(client) else { return }
                var reply: Reply
                var token: UUID?
                do {
                    let request: Request = try channel.read()
                    token = request.token
                    try request.validate()
                    reply = try handle(request)
                } catch let failure as PathFailure {
                    reply = Reply(failedIndex: failure.index, error: failure.failure)
                } catch {
                    reply = Reply(error: error as? Failure ?? .rejected)
                }
                reply.token = token
                try? channel.write(frame(reply))
            }
        }
        source.setCancelHandler {
            close(fd)
            if (try? endpoint.socketExists()) == true { unlink(endpoint.path) }
            close(owner)
        }
        source.resume()
    }

    deinit { source.cancel() }
}
