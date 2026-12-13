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
            XCTAssertEqual($0 as? Failure, .missing)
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
