import AppKit
import PorosCore

let usage = """
poros add [--] PATH... | poros add --stdin0
poros show | hide | clear | remove ID
poros list [--json]     Paths, or objects with id and path
poros status [--json]   Service state and item count
poros help | --help | --version
"""

// Bundle.main can describe the GUI when the helper lives inside its bundle.
func pairedApp() throws -> URL {
    var size: UInt32 = 0
    _ = _NSGetExecutablePath(nil, &size)
    var buffer = [CChar](repeating: 0, count: Int(size))
    guard _NSGetExecutablePath(&buffer, &size) == 0,
          let resolved = realpath(buffer, nil) else { throw ServiceError.launch }
    defer { free(resolved) }
    let cli = URL(fileURLWithPath: String(cString: resolved)).resolvingSymlinksInPath()
    let app = cli.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let gui = app.appendingPathComponent("Contents/MacOS/Poros")
    guard app.pathExtension == "app",
          cli.path == app.appendingPathComponent("Contents/MacOS/poros-cli").path,
          let bundle = Bundle(url: app), bundle.bundleIdentifier == "local.poros",
          bundle.executableURL?.path == gui.path,
          gui.resolvingSymlinksInPath().path == gui.path,
          FileManager.default.isExecutableFile(atPath: gui.path) else { throw ServiceError.launch }
    return app
}

func matches(_ peer: NSRunningApplication?, _ app: URL) -> Bool {
    peer?.bundleIdentifier == "local.poros" &&
    peer?.bundleURL?.resolvingSymlinksInPath().path == app.path &&
    peer?.executableURL?.resolvingSymlinksInPath().path == app.appendingPathComponent("Contents/MacOS/Poros").path
}

func verify(_ fd: Int32, app: URL) throws {
    var pid: pid_t = 0
    var size = socklen_t(MemoryLayout.size(ofValue: pid))
    guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0,
          matches(NSRunningApplication(processIdentifier: pid), app) else {
        throw ServiceError.unsafe
    }
}

func launch(_ app: URL) throws {
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.addsToRecentItems = false
    config.allowsRunningApplicationSubstitution = false
    let done = DispatchSemaphore(value: 0)
    var success = false
    NSWorkspace.shared.openApplication(at: app, configuration: config) { running, error in
        success = error == nil && matches(running, app)
        done.signal()
    }
    guard done.wait(timeout: .now() + 6) == .success, success else { throw ServiceError.launch }
}

func readPaths() throws -> [String] {
    var data = Data()
    while let chunk = try FileHandle.standardInput.read(upToCount: Request.limit + 1 - data.count), !chunk.isEmpty {
        data.append(chunk)
        guard data.count <= Request.limit else { throw Failure.rejected }
    }
    return try Request.stdinPaths(data)
}

func json<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

struct Status: Encodable {
    let state: String
    let count: Int
}

var operation = "arguments"
var paths: [String] = []
do {
    var args = try (1..<Int(CommandLine.argc)).map { index -> String in
        guard let arg = String(validatingUTF8: CommandLine.unsafeArgv[index]!) else { throw Failure.usage }
        if index == 1, PorosCore.Operation(rawValue: arg) != nil { operation = arg }
        return arg
    }
    switch args {
    case ["help"], ["--help"]: print(usage)
    case ["--version"]: print("poros 0.2")
    default:
        let detailed = args.count == 2 && args.last == "--json"
        if args == ["add", "--stdin0"] { args = ["add", "--"] + (try readPaths()) }
        let request = try Request(args)
        paths = request.paths
        let app = try pairedApp()
        let reply = try Endpoint().send(request, verify: { try verify($0, app: app) }, launch: { try launch(app) })
        switch request.op {
        case .list:
            if detailed {
                print(try json(zip(reply.ids, reply.paths).map { ["id": $0.uuidString, "path": $1] }))
            } else { print(try json(reply.paths)) }
        case .status:
            let state = reply.running ? "running" : "stopped"
            print(detailed ? try json(Status(state: state, count: reply.count)) : "\(state) \(reply.count)")
        default: break
        }
    }
} catch {
    let pathError = error as? PathFailure
    let failure = pathError?.failure ?? (error as? Failure) ?? .unavailable
    var message = (error as? ServiceError)?.rawValue ?? failure.message
    if operation == "remove" && failure == .missing { message = "Unknown shelf ID." }
    if let pathError {
        let path = paths[pathError.index]
        message += " " + path.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
    }
    fputs("poros: \(operation): \(message)\n", stderr)
    exit(failure.rawValue)
}
