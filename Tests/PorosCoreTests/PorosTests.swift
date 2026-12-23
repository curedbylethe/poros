import XCTest
@testable import PorosCore

private extension Shelf {
    func apply(_ request: Request) throws -> Reply {
        let change = try Change(request, layout: layout)
        return try commit(change)
    }
}

final class PorosTests: XCTestCase {
    let root = "/private/tmp/poros-\(UUID().uuidString)"
    let files = FileManager.default

    override func setUpWithError() throws {
        try files.createDirectory(atPath: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try files.removeItem(atPath: root)
    }

    private func stageAndCommit(
        _ rawPaths: [String],
        cwd: String? = nil,
        shelf: Shelf,
        policy: SpoolPolicy = .defaultPolicy
    ) throws -> Reply {
        let sources = try SpoolStager.openAndValidateSources(rawPaths, cwd: cwd ?? root, policy: policy)
        let batch = try SpoolStager.stageBatch(sources: sources, layout: shelf.layout, policy: policy)
        defer { batch.cleanup() }
        let request = try Request(op: .add, batchId: batch.batchId, objects: batch.refs)
        return try shelf.apply(request)
    }

    func testArguments() throws {
        for args in [[], ["clear", "x"], ["list", "x"], ["unknown"],
                     ["show", "--json"], ["hide", "x"], ["remove"], ["remove", "42"], ["status", "x"]] {
            XCTAssertThrowsError(try Request(nonAddArguments: args))
        }
        for addArgs in [[], ["-x"], [""]] {
            XCTAssertThrowsError(try Request.parseAddOperands(addArgs[...]))
        }
        XCTAssertEqual(
            try Request.parseAddOperands(["--", "-x", "文 件", "/tmp"][...]),
            ["-x", "文 件", "/tmp"]
        )
        XCTAssertThrowsError(try Request(op: .add, batchId: UUID(), objects: []))
        XCTAssertThrowsError(try Request(op: .clear, id: UUID()))
        XCTAssertThrowsError(try Request(op: .remove))
    }

    func testPutHoldsSelectedSnapshotsAcrossShelfCleanup() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let shelf = Shelf(layout: endpoint.layout)
        let queue = DispatchQueue(label: "test.put.shelf")
        let names = (1...20).map { "file-\($0)" }
        let paths = names.map { root + "/" + $0 }
        for (name, path) in zip(names, paths) {
            try name.write(toFile: path, atomically: true, encoding: .utf8)
        }
        let quarantine = Array("0081;66b99830;PorosTest;".utf8)
        XCTAssertEqual(setxattr(paths[0], SpoolPolicy.quarantineXattr, quarantine, quarantine.count, 0, 0), 0)
        let listed = try stageAndCommit(paths, shelf: shelf)
        let ids = queue.sync { shelf.items.map(\.id) }
        XCTAssertEqual(ids.count, 20)
        XCTAssertEqual(listed.count, 20)
        for invalid in [[], ["0"], ["+1"], ["1,,2"], ["3...1"], ["1...21"], ["--all", "1"]] {
            XCTAssertThrowsError(try PutSelection(invalid))
        }
        let selection = try PutSelection(["1,3,6...9,\(ids[1]),1"])
        XCTAssertEqual(try selection.resolve(in: shelf.items).map(\.id),
                       [0, 1, 2, 5, 6, 7, 8].map { ids[$0] })

        let listener = try Listener(endpoint: endpoint, openFiles: { selection in
            try queue.sync { try shelf.openForPut(selection) }
        }) { _ in
            XCTFail("Unexpected command")
            return Reply(error: .rejected)
        }
        defer { withExtendedLifetime(listener) {} }

        let destination = root + "/output"
        try files.createDirectory(atPath: destination, withIntermediateDirectories: false)
        let inheritACL = Process()
        inheritACL.executableURL = URL(fileURLWithPath: "/bin/chmod")
        inheritACL.arguments = ["+a", "everyone allow list,search,file_inherit,directory_inherit", destination]
        try inheritACL.run()
        inheritACL.waitUntilExit()
        XCTAssertEqual(inheritACL.terminationStatus, 0)
        let request = try Request(op: .put, selection: .all)
        var received: [Int32] = []
        _ = try endpoint.send(request, consumeFiles: { opened in
            XCTAssertEqual(opened.map { $0.item.id }, ids)
            received = opened.map(\.fd)
            XCTAssertTrue(received.allSatisfy { fcntl($0, F_GETFD) == FD_CLOEXEC })
            queue.sync {
                shelf.clear()
                shelf.shutdownCleanup()
            }
            XCTAssertFalse(self.files.fileExists(atPath: endpoint.layout.objectsDir + "/" + ids[0].uuidString))
            XCTAssertEqual(try Put.copy(opened, to: destination), names)
            for fd in received { XCTAssertEqual(lseek(fd, 0, SEEK_SET), 0) }
            XCTAssertEqual(try Put.copy(opened, to: destination, asDirectory: "Group"), names)
            let first = try XCTUnwrap(opened.first)
            XCTAssertThrowsError(try Put.copy([first, first], to: destination, asDirectory: "Group")) {
                XCTAssertEqual(($0 as? PutError)?.message, "Destination already exists.")
                XCTAssertEqual(($0 as? PutError)?.completed, [])
            }
            XCTAssertThrowsError(try Put.copy([first, first], to: destination, asDirectory: "Conflict")) {
                XCTAssertEqual(($0 as? PutError)?.message, "Selected files have conflicting names.")
            }
        }) { XCTFail("Put must not launch the GUI") }
        XCTAssertTrue(received.allSatisfy { fcntl($0, F_GETFD) == -1 && errno == EBADF })
        func checkPrivate(_ path: String, mode: mode_t) {
            var info = stat()
            XCTAssertEqual(lstat(path, &info), 0)
            XCTAssertEqual(info.st_mode & 0o777, mode)
            if let acl = acl_get_file(path, ACL_TYPE_EXTENDED) {
                defer { acl_free(UnsafeMutableRawPointer(acl)) }
                var entry: acl_entry_t?
                XCTAssertNotEqual(acl_get_entry(acl, ACL_FIRST_ENTRY.rawValue, &entry), 0)
            }
        }
        let group = destination + "/Group"
        XCTAssertEqual(Set(try files.contentsOfDirectory(atPath: destination)), Set(names + ["Group"]))
        checkPrivate(group, mode: 0o700)
        for directory in [destination, group] {
            var copiedQuarantine = [UInt8](repeating: 0, count: quarantine.count)
            XCTAssertEqual(getxattr(directory + "/" + names[0], SpoolPolicy.quarantineXattr,
                                    &copiedQuarantine, copiedQuarantine.count, 0, 0), quarantine.count)
            XCTAssertEqual(copiedQuarantine, quarantine)
            for name in names {
                let path = directory + "/" + name
                XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), name)
                checkPrivate(path, mode: 0o600)
            }
        }
    }

    func testPutRejectsUnexpectedDescriptorCount() throws {
        var sockets: [Int32] = [-1, -1]
        XCTAssertEqual(socketpair(AF_UNIX, SOCK_STREAM, 0, &sockets), 0)
        defer { for socket in sockets { close(socket) } }
        let other = open("/dev/null", O_RDONLY | O_CLOEXEC)
        XCTAssertGreaterThanOrEqual(other, 0)
        defer { close(other) }
        try Channel(sockets[0]).sendFiles([other, other])
        XCTAssertThrowsError(try Channel(sockets[1]).receiveFiles(count: 1))
    }

    func testAtomicShelf() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let path = root + "/文 件\n$(false)"
        let second = root + "/second.txt"
        try "original".write(toFile: path, atomically: true, encoding: .utf8)
        try "second".write(toFile: second, atomically: true, encoding: .utf8)
        try files.createSymbolicLink(atPath: root + "/link", withDestinationPath: path)

        _ = try stageAndCommit(["link", second, path], cwd: root, shelf: shelf)
        XCTAssertEqual(shelf.items.map(\.name), ["link", "second.txt"])

        for bad in ["/dev/null", root + "/missing", root] {
            XCTAssertThrowsError(try stageAndCommit([path, bad], shelf: shelf))
        }

        let listed = try shelf.apply(Request(nonAddArguments: ["list"]))
        XCTAssertEqual(listed.items.map(\.name), ["link", "second.txt"])

        _ = try shelf.apply(Request(nonAddArguments: ["clear"]))
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(try String(contentsOfFile: path), "original")
        XCTAssertTrue(files.fileExists(atPath: root + "/link"))
    }

    func testCapacity() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let paths = (0...20).map { root + "/file-\($0).txt" }
        for (i, path) in paths.enumerated() {
            try "item-\(i)".write(toFile: path, atomically: true, encoding: .utf8)
        }

        XCTAssertThrowsError(try stageAndCommit(paths, shelf: shelf))
        XCTAssertTrue(shelf.items.isEmpty)

        for path in paths {
            _ = try stageAndCommit([path], shelf: shelf)
        }
        let listed = try shelf.apply(Request(nonAddArguments: ["list"]))
        XCTAssertEqual(listed.items.map(\.name), (1...20).reversed().map { "file-\($0).txt" })
        XCTAssertEqual(shelf.retiredCount, 1)
    }

    func testSocketRecoveryAndConcurrency() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let shelf = Shelf(layout: endpoint.layout)
        let queue = DispatchQueue(label: "test.shelf")

        func send(_ request: Request) throws -> Reply {
            try endpoint.send(request) { throw Failure.unavailable }
        }
        func addFile(_ path: String) throws -> Reply {
            let sources = try SpoolStager.openAndValidateSources([path], cwd: root)
            let batch = try SpoolStager.stageBatch(sources: sources, layout: endpoint.layout)
            defer { batch.cleanup() }
            return try send(Request(op: .add, batchId: batch.batchId, objects: batch.refs))
        }

        XCTAssertEqual(try send(Request(nonAddArguments: ["list"])).items, [])
        XCTAssertThrowsError(try SpoolStager.openAndValidateSources([root], cwd: root))

        let stale = socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertEqual(endpoint.address { Darwin.bind(stale, $0, $1) }, 0)
        close(stale)
        XCTAssertEqual(chmod(endpoint.path, 0o600), 0)

        let server = try Listener(endpoint: endpoint, onAcquiredLock: { shelf.startupRecovery() }) { request in
            let change = try Change(request, layout: endpoint.layout)
            return try queue.sync { try shelf.commit(change) }
        }
        defer { withExtendedLifetime(server) {} }
        XCTAssertThrowsError(try Listener(endpoint: endpoint) { _ in Reply() })

        for json in ["{", "{}", #"{"v":3,"op":"clear"}"#,
                     #"{"v":3,"op":"clear","id":"00000000-0000-0000-0000-000000000000"}"#] {
            let fd = try XCTUnwrap(endpoint.connectIfPresent())
            defer { close(fd) }
            let channel = try Channel(fd)
            try channel.write(Data([0, 0, 0, UInt8(json.utf8.count)]) + Data(json.utf8))
            let reply: Reply = try channel.read()
            XCTAssertNotNil(reply.error)
        }

        DispatchQueue.concurrentPerform(iterations: 5) { index in
            do {
                let path = root + "/conc-\(index).txt"
                try "c-\(index)".write(toFile: path, atomically: true, encoding: .utf8)
                _ = try addFile(path)
            } catch {
                XCTFail("\(error)")
            }
        }
        XCTAssertThrowsError(try SpoolStager.openAndValidateSources([root + "/missing"], cwd: root)) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .missing)
        }
        XCTAssertEqual(try send(Request(nonAddArguments: ["list"])).items.count, 5)
        _ = try send(Request(nonAddArguments: ["clear"]))
        XCTAssertEqual(try send(Request(nonAddArguments: ["list"])).items, [])
    }

    func testUnsafeEndpoints() throws {
        let directory = root + "/run"
        let endpoint = try Endpoint(directory: directory)
        try "keep".write(toFile: endpoint.path, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Listener(endpoint: endpoint) { _ in Reply() })
        XCTAssertEqual(try String(contentsOfFile: endpoint.path), "keep")
        XCTAssertEqual(chmod(directory, 0o755), 0)
        XCTAssertThrowsError(try Endpoint(directory: directory))
        try files.createSymbolicLink(atPath: root + "/alias", withDestinationPath: directory)
        XCTAssertThrowsError(try Endpoint(directory: root + "/alias"))
    }

    func testLaunchAndSnapshotIndependence() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        var listener: Listener?
        let shelf = Shelf(layout: endpoint.layout)
        let path = root + "/file.txt"
        try "first".write(toFile: path, atomically: true, encoding: .utf8)

        let sources = try SpoolStager.openAndValidateSources([path], cwd: root)
        let batch = try SpoolStager.stageBatch(sources: sources, layout: endpoint.layout)
        defer { batch.cleanup() }
        _ = try endpoint.send(Request(op: .add, batchId: batch.batchId, objects: batch.refs)) {
            listener = try Listener(endpoint: endpoint) { request in
                let change = try Change(request, layout: endpoint.layout)
                return try shelf.commit(change)
            }
        }
        defer { withExtendedLifetime(listener) {} }

        let item = try XCTUnwrap(shelf.items.first)
        XCTAssertNil(shelf.canOffer([item]))

        // Replacing or deleting original file must not invalidate snapshot.
        try files.moveItem(atPath: path, toPath: path + ".old")
        try "second".write(toFile: path, atomically: true, encoding: .utf8)
        XCTAssertNil(shelf.canOffer([item]))
        XCTAssertEqual(try String(contentsOf: item.url), "first")

        // Tampering with staged object under spool/objects must fail canOffer.
        try files.removeItem(at: item.url)
        XCTAssertEqual(shelf.canOffer([item]), item)
    }

    func testStdinNameArguments() throws {
        XCTAssertEqual(try Request.parseStdinName(["--stdin", "--name", "-a b.log"]), "-a b.log")
        XCTAssertEqual(try Request.parseStdinName(["--name", "a.log", "--stdin"]), "a.log")
        for paths in [["a"], ["--", "--stdin"], ["--stdin0"], []] {
            XCTAssertNil(try Request.parseStdinName(paths[...]))
        }
        for args in [["--stdin"], ["--name", "a"], ["--stdin", "--name"], ["--stdin", "--name", "a", "b"],
                     ["--stdin", "a", "--name"], ["--stdin", "--name", ""], ["--stdin", "--name", ".."],
                     ["--stdin", "--name", "a/b"], ["--stdin", "--name", String(repeating: "a", count: 256)]] {
            XCTAssertThrowsError(try Request.parseStdinName(args[...]), "\(args)") {
                XCTAssertEqual($0 as? Failure, .usage)
            }
        }
    }

    func testStdinBoundaries() throws {
        let names = ["-n", "a b", "a\nb", "文", "'$(false)'"]
        let paths = try Request.stdinPaths(Data((names.joined(separator: "\0") + "\0").utf8))
        XCTAssertEqual(paths, names)
        for bytes: [UInt8] in [[], [0], [65], [65, 0, 0], [255, 0]] {
            XCTAssertThrowsError(try Request.stdinPaths(Data(bytes))) { XCTAssertEqual($0 as? Failure, .usage) }
        }
        for data in [Data(repeating: 65, count: 131073), Data(String(repeating: "a\0", count: 257).utf8)] {
            XCTAssertThrowsError(try Request.stdinPaths(data)) { XCTAssertEqual($0 as? Failure, .rejected) }
        }
    }

    func testIDsAndVisibility() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        var visibility: [Bool] = []
        shelf.onVisibility = { visibility.append($0) }

        let first = root + "/a.txt"
        let second = root + "/file.txt"
        try "one".write(toFile: first, atomically: true, encoding: .utf8)
        try "two".write(toFile: second, atomically: true, encoding: .utf8)
        _ = try stageAndCommit([first, second], shelf: shelf)
        let firstID = shelf.items[0].id
        let secondID = shelf.items[1].id

        for op in ["show", "hide"] { _ = try shelf.apply(Request(nonAddArguments: [op])) }
        XCTAssertEqual(visibility, [true, false])

        // Re-adding creates a fresh snapshot with a new UUID.
        try "updated".write(toFile: second, atomically: true, encoding: .utf8)
        _ = try stageAndCommit([second], shelf: shelf)
        XCTAssertEqual(shelf.items.count, 3)
        XCTAssertNotEqual(shelf.items[0].id, secondID)
        XCTAssertEqual(try String(contentsOf: shelf.items[0].url), "updated")
        XCTAssertEqual(try String(contentsOf: shelf.items[2].url), "two")

        _ = try shelf.apply(Request(nonAddArguments: ["remove", firstID.uuidString]))
        XCTAssertEqual(try shelf.apply(Request(nonAddArguments: ["remove", firstID.uuidString])).error, .missing)
        XCTAssertEqual(try shelf.apply(Request(nonAddArguments: ["status", "--json"])).count, 2)
    }

    func testStoppedCommandsAndLaunchFailure() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        var starts = 0
        func send(_ args: [String]) throws -> Reply {
            try endpoint.send(Request(nonAddArguments: args)) { starts += 1; throw ServiceError.launch }
        }
        for op in ["list", "status", "clear", "hide"] { XCTAssertFalse(try send([op]).running) }
        XCTAssertThrowsError(try send(["remove", UUID().uuidString])) { XCTAssertEqual($0 as? Failure, .missing) }
        XCTAssertEqual(starts, 0)
        XCTAssertThrowsError(try send(["show"]))
        let ref = StagedRef(objectId: UUID(), filename: "f.txt", size: 1, method: .clone)
        XCTAssertThrowsError(try endpoint.send(Request(op: .add, batchId: UUID(), objects: [ref])) {
            starts += 1
            throw ServiceError.launch
        })
        XCTAssertEqual(starts, 2)
    }

    func testDeniedBatch() throws {
        let ok = root + "/ok.txt"
        let denied = root + "/denied.txt"
        try "ok".write(toFile: ok, atomically: true, encoding: .utf8)
        XCTAssertTrue(files.createFile(atPath: denied, contents: Data("secret".utf8)))
        XCTAssertEqual(chmod(denied, 0), 0)
        let layout = try SpoolLayout(directory: root + "/run")
        XCTAssertThrowsError(try SpoolStager.openAndValidateSources([ok, denied], cwd: root)) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .denied)
            XCTAssertEqual(($0 as? PathFailure)?.index, 1)
        }
        XCTAssertFalse(files.fileExists(atPath: layout.objectsDir))
    }

    func testPartialAndOversizedFrames() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let listener = try Listener(endpoint: endpoint) { _ in XCTFail("Unexpected commit"); return Reply() }
        defer { withExtendedLifetime(listener) {} }
        for bytes: [UInt8] in [[0, 0], [0, 0, 0, 4, 123], [0, 2, 0, 1], [0, 0, 0, 1, 255]] {
            let fd = try XCTUnwrap(endpoint.connectIfPresent())
            defer { close(fd) }
            let channel = try Channel(fd)
            try channel.write(Data(bytes))
            shutdown(fd, SHUT_WR)
            let reply: Reply = try channel.read()
            XCTAssertNotNil(reply.error)
        }
    }

    func testLostReplyNeverReplays() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(fd) }
        XCTAssertEqual(endpoint.address { Darwin.bind(fd, $0, $1) }, 0)
        XCTAssertEqual(chmod(endpoint.path, 0o600), 0)
        XCTAssertEqual(listen(fd, 1), 0)
        let received = expectation(description: "One mutation delivered")
        DispatchQueue.global().async {
            let peer = accept(fd, nil, nil)
            defer { close(peer) }
            let request: Request? = try? Channel(peer).read()
            XCTAssertEqual(request?.op, .clear)
            received.fulfill()
        }
        XCTAssertThrowsError(try endpoint.send(Request(nonAddArguments: ["clear"])) { XCTFail("Replayed") }) {
            XCTAssertEqual($0 as? Failure, .unknown)
        }
        wait(for: [received], timeout: 1)
    }

    func testColdStartRace() throws {
        let previousMask = umask(0o077)
        defer { umask(previousMask) }
        let endpoint = try Endpoint(directory: root + "/run")
        let queue = DispatchQueue(label: "test.cold")
        let shelf = Shelf(layout: endpoint.layout)
        var listener: Listener?
        var launches = 0
        let file = root + "/race.txt"
        try "race".write(toFile: file, atomically: true, encoding: .utf8)

        DispatchQueue.concurrentPerform(iterations: 6) { _ in
            do {
                let sources = try SpoolStager.openAndValidateSources([file], cwd: root)
                let batch = try SpoolStager.stageBatch(sources: sources, layout: endpoint.layout)
                defer { batch.cleanup() }
                let request = try Request(op: .add, batchId: batch.batchId, objects: batch.refs)
                _ = try endpoint.send(request) {
                    try queue.sync {
                        launches += 1
                        listener = try Listener(endpoint: endpoint) { req in
                            let change = try Change(req, layout: endpoint.layout)
                            return try queue.sync { try shelf.commit(change) }
                        }
                    }
                }
            } catch { XCTFail("\(error)") }
        }
        XCTAssertNotNil(listener)
        XCTAssertEqual(launches, 1)
        XCTAssertEqual(shelf.items.count, 6)
    }

    func testVersionBoundsAndBusyServer() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let listener = try Listener(endpoint: endpoint) { _ in XCTFail("Unexpected commit"); return Reply() }
        defer { withExtendedLifetime(listener) {} }

        // Old v3 client against v4 server.
        let fd = try XCTUnwrap(endpoint.connectIfPresent())
        defer { close(fd) }
        let channel = try Channel(fd)
        let old = Data(#"{"v":3,"op":"clear"}"#.utf8)
        try channel.write(Data([0, 0, 0, UInt8(old.count)]) + old)
        let reply: Reply = try channel.read()
        XCTAssertEqual(reply.error, .incompatible)

        // Oversized batch > 20 items rejected.
        let refs = (0..<21).map { StagedRef(objectId: UUID(), filename: "\($0).txt", size: 1, method: .clone) }
        XCTAssertThrowsError(try Request(op: .add, batchId: UUID(), objects: refs)) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }

        // Busy server (> 8 simultaneous connections).
        let stalled = try (0..<8).map { _ in try XCTUnwrap(endpoint.connectIfPresent()) }
        defer { stalled.forEach { close($0) } }
        let extra = try XCTUnwrap(endpoint.connectIfPresent())
        defer { close(extra) }
        let busy: Reply = try Channel(extra).read()
        XCTAssertEqual(busy.busy, true)
    }

    func testIncompatibleOlderServerRejectedWithoutRestart() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(fd) }
        XCTAssertEqual(endpoint.address { Darwin.bind(fd, $0, $1) }, 0)
        XCTAssertEqual(chmod(endpoint.path, 0o600), 0)
        XCTAssertEqual(listen(fd, 1), 0)

        let done = expectation(description: "Mock v3 server responded")
        DispatchQueue.global().async {
            let peer = accept(fd, nil, nil)
            defer { close(peer); done.fulfill() }
            // Read length-prefixed v4 request and answer with v3 incompatible reply.
            var hdr = [UInt8](repeating: 0, count: 4)
            _ = Darwin.read(peer, &hdr, 4)
            let body = Data(#"{"v":3,"error":"incompatible"}"#.utf8)
            var len = UInt32(body.count).bigEndian
            var frame = Data(bytes: &len, count: 4)
            frame.append(body)
            _ = frame.withUnsafeBytes { Darwin.write(peer, $0.baseAddress!, frame.count) }
        }

        XCTAssertThrowsError(try endpoint.send(Request(nonAddArguments: ["status"])) {
            XCTFail("Must not restart an incompatible server")
        }) {
            XCTAssertEqual($0 as? Failure, .incompatible)
        }
        wait(for: [done], timeout: 2)
    }

    func testIdleFrameDeadline() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let listener = try Listener(endpoint: endpoint) { _ in XCTFail("Unexpected commit"); return Reply() }
        defer { withExtendedLifetime(listener) {} }
        let fd = try XCTUnwrap(endpoint.connectIfPresent())
        defer { close(fd) }
        let channel = try Channel(fd)
        try channel.write(Data([0]))
        var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        XCTAssertEqual(poll(&event, 1, 6000), 1)
        let reply: Reply = try channel.read()
        XCTAssertEqual(reply.error, .unavailable)
    }
}
