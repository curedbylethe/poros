import XCTest
@testable import PorosCore

private extension Shelf {
    func apply(_ request: Request) throws -> Reply { commit(try Change(request)) }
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

    func testArguments() throws {
        for args in [[], ["add"], ["add", ""], ["add", "--"], ["add", "-x"],
                     ["clear", "x"], ["list", "x"], ["unknown"]] {
            XCTAssertThrowsError(try Request(args))
        }
        let add = try Request(["add", "--", "-x", "文 件", "/tmp"], cwd: root)
        XCTAssertEqual(add.paths, [root + "/-x", root + "/文 件", "/tmp"])
    }

    func testAtomicShelf() throws {
        let shelf = Shelf()
        let path = root + "/文 件\n$(false)"
        try "original".write(toFile: path, atomically: true, encoding: .utf8)
        try files.createSymbolicLink(atPath: root + "/link", withDestinationPath: path)
        _ = try shelf.apply(Request(["add", "link", root, path], cwd: root))
        XCTAssertEqual(shelf.items.map { $0.url.path }, [path, root])
        _ = try shelf.apply(Request(["add", root]))
        for bad in ["/dev/null", root + "/missing"] {
            XCTAssertThrowsError(try shelf.apply(Request(["add", path, bad])))
        }
        XCTAssertEqual(try shelf.apply(Request(["list"])).paths, [root, path])
        _ = try shelf.apply(Request(["clear"]))
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(try String(contentsOfFile: path), "original")
        XCTAssertTrue(files.fileExists(atPath: root + "/link"))
    }

    func testCapacity() throws {
        let paths = (0...20).map { root + "/\($0)" }
        for path in paths { try files.createDirectory(atPath: path, withIntermediateDirectories: false) }
        let shelf = Shelf()
        XCTAssertThrowsError(try shelf.apply(Request(["add"] + paths)))
        XCTAssertTrue(shelf.items.isEmpty)
        for path in paths { _ = try shelf.apply(Request(["add", path])) }
        XCTAssertEqual(try shelf.apply(Request(["list"])).paths, Array(paths.reversed().prefix(20)))
    }

    func testSocketRecoveryAndConcurrency() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let shelf = Shelf()
        let queue = DispatchQueue(label: "test.shelf")
        func send(_ args: [String]) throws -> Reply {
            try endpoint.send(Request(args)) { throw Failure.unavailable }
        }
        XCTAssertEqual(try send(["list"]).paths, [])
        XCTAssertThrowsError(try send(["add", root]))
        let stale = socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertEqual(endpoint.address { Darwin.bind(stale, $0, $1) }, 0)
        close(stale)
        XCTAssertEqual(chmod(endpoint.path, 0o600), 0)
        let server = try Listener(endpoint: endpoint) { request in
            try queue.sync { try shelf.apply(request) }
        }
        defer { withExtendedLifetime(server) {} }
        XCTAssertThrowsError(try Listener(endpoint: endpoint, handle: shelf.apply))
        for json in ["{", "{}", #"{"v":1,"op":"add","paths":["relative"]}"#,
                     #"{"v":2,"op":"clear","paths":[]}"#] {
            let fd = try XCTUnwrap(endpoint.connectIfPresent())
            defer { close(fd) }
            let channel = try Channel(fd)
            try channel.write(Data([0, 0, 0, UInt8(json.utf8.count)]) + Data(json.utf8))
            let reply: Reply = try channel.read()
            XCTAssertNotNil(reply.error)
        }
        DispatchQueue.concurrentPerform(iterations: 5) { index in
            do {
                let path = root + "/\(index)"
                try files.createDirectory(atPath: path, withIntermediateDirectories: false)
                _ = try send(["add", path])
            } catch { XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try send(["add", root + "/missing"])) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .missing)
        }
        XCTAssertEqual(try send(["list"]).paths.count, 5)
        _ = try send(["clear"])
        XCTAssertEqual(try send(["list"]).paths, [])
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

    func testLaunchAndReplacement() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        var listener: Listener?
        let shelf = Shelf()
        let path = root + "/file"
        try "first".write(toFile: path, atomically: true, encoding: .utf8)
        _ = try endpoint.send(Request(["add", path])) {
            listener = try Listener(endpoint: endpoint, handle: shelf.apply)
        }
        defer { withExtendedLifetime(listener) {} }
        let item = try XCTUnwrap(shelf.items.first)
        XCTAssertTrue(item.available)
        try files.moveItem(atPath: path, toPath: path + ".old")
        try "second".write(toFile: path, atomically: true, encoding: .utf8)
        XCTAssertFalse(item.available)
    }
}

extension PorosTests {
    func testStdinBoundaries() throws {
        let names = ["-n", "a b", "a\nb", "文", "'$(false)'"]
        let paths = try Request.stdinPaths(Data((names.joined(separator: "\0") + "\0").utf8))
        XCTAssertEqual(try Request(["add", "--"] + paths, cwd: root).paths, names.map { root + "/" + $0 })
        for bytes: [UInt8] in [[], [0], [65], [65, 0, 0], [255, 0]] {
            XCTAssertThrowsError(try Request.stdinPaths(Data(bytes))) { XCTAssertEqual($0 as? Failure, .usage) }
        }
        for data in [Data(repeating: 65, count: 131073), Data(String(repeating: "a\0", count: 257).utf8)] {
            XCTAssertThrowsError(try Request.stdinPaths(data)) { XCTAssertEqual($0 as? Failure, .rejected) }
        }
    }

    func testIDsAndVisibility() throws {
        let shelf = Shelf()
        var visibility: [Bool] = []
        shelf.onVisibility = { visibility.append($0) }
        let path = root + "/file"
        try "one".write(toFile: path, atomically: true, encoding: .utf8)
        _ = try shelf.apply(Request(["add", root, path]))
        let id = shelf.items[1].id
        for op in ["show", "hide"] { _ = try shelf.apply(Request([op])) }
        XCTAssertEqual(visibility, [true, false])
        _ = try shelf.apply(Request(["add", path]))
        XCTAssertEqual(try shelf.apply(Request(["list", "--json"])).ids.first, id)
        try "two".write(toFile: path, atomically: true, encoding: .utf8)
        XCTAssertFalse(shelf.items[0].available)
        _ = try shelf.apply(Request(["add", path]))
        XCTAssertNotEqual(shelf.items[0].id, id)
        XCTAssertEqual(try shelf.apply(Request(["remove", id.uuidString])).error, .missing)
        XCTAssertEqual(try shelf.apply(Request(["status", "--json"])).count, 2)
        _ = try shelf.apply(Request(["remove", shelf.items[0].id.uuidString]))
        XCTAssertEqual(shelf.items.map { $0.url.path }, [root])
        for args in [["show", "--json"], ["hide", "x"], ["remove"], ["remove", "42"], ["status", "x"]] {
            XCTAssertThrowsError(try Request(args))
        }
    }

    func testStoppedCommandsAndLaunchFailure() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        var starts = 0
        func send(_ args: [String]) throws -> Reply {
            try endpoint.send(Request(args)) { starts += 1; throw ServiceError.launch }
        }
        for op in ["list", "status", "clear", "hide"] { XCTAssertFalse(try send([op]).running) }
        XCTAssertThrowsError(try send(["remove", UUID().uuidString])) { XCTAssertEqual($0 as? Failure, .missing) }
        XCTAssertEqual(starts, 0)
        XCTAssertThrowsError(try send(["show"]))
        XCTAssertThrowsError(try send(["add", root]))
        XCTAssertEqual(starts, 2)
    }

    func testDeniedBatch() throws {
        let path = root + "/denied"
        XCTAssertTrue(files.createFile(atPath: path, contents: Data()))
        XCTAssertEqual(chmod(path, 0), 0)
        let shelf = Shelf()
        XCTAssertThrowsError(try shelf.apply(Request(["add", root, path]))) {
            XCTAssertEqual(($0 as? PathFailure)?.failure, .denied)
            XCTAssertEqual(($0 as? PathFailure)?.index, 1)
        }
        XCTAssertTrue(shelf.items.isEmpty)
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
        XCTAssertThrowsError(try endpoint.send(Request(["clear"])) { XCTFail("Replayed") }) {
            XCTAssertEqual($0 as? Failure, .unknown)
        }
        wait(for: [received], timeout: 1)
    }
}

extension PorosTests {
    func testColdStartRace() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let queue = DispatchQueue(label: "test.cold")
        let shelf = Shelf()
        var listener: Listener?
        var launches = 0
        DispatchQueue.concurrentPerform(iterations: 6) { _ in
            do {
                _ = try endpoint.send(Request(["add", root])) {
                    try queue.sync {
                        launches += 1
                        listener = try Listener(endpoint: endpoint) { request in
                            try queue.sync { try shelf.apply(request) }
                        }
                    }
                }
            } catch { XCTFail("\(error)") }
        }
        XCTAssertNotNil(listener)
        XCTAssertEqual(launches, 1)
        XCTAssertEqual(shelf.items.count, 1)
    }

    func testVersionBoundsAndBusyServer() throws {
        let endpoint = try Endpoint(directory: root + "/run")
        let listener = try Listener(endpoint: endpoint) { _ in XCTFail("Unexpected commit"); return Reply() }
        defer { withExtendedLifetime(listener) {} }
        let fd = try XCTUnwrap(endpoint.connectIfPresent())
        defer { close(fd) }
        let channel = try Channel(fd)
        let old = Data(#"{"v":1,"op":"clear","paths":[]}"#.utf8)
        try channel.write(Data([0, 0, 0, UInt8(old.count)]) + old)
        let reply: Reply = try channel.read()
        XCTAssertEqual(reply.error, .incompatible)
        let paths = Array(repeating: "/" + String(repeating: "a", count: 800), count: 200)
        XCTAssertThrowsError(try endpoint.send(Request(["add"] + paths)) {}) {
            XCTAssertEqual($0 as? Failure, .rejected)
        }
        let stalled = try (0..<8).map { _ in try XCTUnwrap(endpoint.connectIfPresent()) }
        defer { stalled.forEach { close($0) } }
        let extra = try XCTUnwrap(endpoint.connectIfPresent())
        defer { close(extra) }
        let busy: Reply = try Channel(extra).read()
        XCTAssertEqual(busy.busy, true)
    }
}

extension PorosTests {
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
