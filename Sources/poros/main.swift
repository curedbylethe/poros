import AppKit
import PorosCore

let usage = """
poros add [--] PATH... | poros add --stdin0
poros show | hide | clear | remove ID
poros list [--json]     Paths, or objects with id and path
poros status [--json]   Service state and item count
poros help | --help | --version
"""

let app = Bundle.main.executableURL!.resolvingSymlinksInPath()
    .deletingLastPathComponent().appendingPathComponent("ClipScylf.app")
    .resolvingSymlinksInPath()

func verify(_ fd: Int32) throws {
    var pid: pid_t = 0
    var size = socklen_t(MemoryLayout.size(ofValue: pid))
    guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0,
          let peer = NSRunningApplication(processIdentifier: pid),
          peer.bundleIdentifier == "local.poros",
          peer.bundleURL?.resolvingSymlinksInPath().path == app.path else {
        throw ServiceError.unsafe
    }
}

func launch() throws {
    guard Bundle(url: app)?.bundleIdentifier == "local.poros",
          Bundle(url: app)?.executableURL?.lastPathComponent == "PorosGUI" else { throw ServiceError.launch }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.addsToRecentItems = false
    config.allowsRunningApplicationSubstitution = false
    let done = DispatchSemaphore(value: 0)
    var success = false
    NSWorkspace.shared.openApplication(at: app, configuration: config) { running, error in
        success = error == nil && running?.bundleURL?.resolvingSymlinksInPath().path == app.path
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
        let reply = try Endpoint().send(request, verify: verify, launch: launch)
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
