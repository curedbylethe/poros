import AppKit
import PorosCore

let usage = """
poros add [--] PATH... | poros add --stdin0
COMMAND | poros add --stdin --name NAME
    Stage the output of COMMAND as one file called NAME (128 MiB maximum).
poros show | hide | clear | remove ID | quit
poros list [--json | --numbered]
poros put (SELECTION | --all) [--to DIR] [--as-dir NAME]
    Use numbers, inclusive ranges (1,3,6...9), or shelf UUIDs.
    Copy into DIR or the working directory without replacing existing files.
    Use --as-dir NAME to copy into a new subdirectory. NAME must be a single directory name.
poros status [--json]   Service state and item count
poros integration install yazi | poros integration doctor yazi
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

func quit(_ app: URL) throws {
    let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "local.poros")
        .filter { !$0.isTerminated }
    guard !runningApps.isEmpty else { return }
    guard let running = runningApps.first(where: { matches($0, app) }) else {
        throw ServiceError.unsafe
    }
    guard running.terminate() || running.isTerminated else { throw ServiceError.quit }
    let deadline = DispatchTime.now() + .seconds(10)
    while !running.isTerminated {
        guard DispatchTime.now() < deadline else { throw ServiceError.quit }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }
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

func putArguments(_ arguments: ArraySlice<String>, cwd: String) throws -> (PutSelection, String, String?) {
    var selectors: [String] = []
    var directory: String?
    var directoryName: String?
    var remaining = arguments
    while let next = remaining.popFirst() {
        guard next == "--to" || next == "--as-dir" else {
            selectors.append(next)
            continue
        }
        let isParent = next == "--to"
        guard (isParent ? directory : directoryName) == nil else {
            throw PutError.usage("\(next) can only be used once.")
        }
        let operand = isParent ? "directory path" : "single directory name"
        guard let value = remaining.popFirst(), !["--to", "--as-dir", "--all"].contains(value),
              isParent ? !value.isEmpty : SpoolLayout.isValidFilename(value) else {
            throw PutError.usage("\(next) requires a \(operand).")
        }
        if isParent { directory = value } else { directoryName = value }
    }
    return (try PutSelection(selectors), directory ?? cwd, directoryName)
}

var operation = "arguments"
var rawPaths: [String] = []
var stdinName: String?
let cwd = FileManager.default.currentDirectoryPath

do {
    let args = try (1..<Int(CommandLine.argc)).map { index -> String in
        guard let arg = String(validatingUTF8: CommandLine.unsafeArgv[index]!) else { throw Failure.usage }
        if index == 1, arg == "quit" || arg == "integration" || PorosCore.Operation(rawValue: arg) != nil { operation = arg }
        return arg
    }
    switch args {
    case ["help"], ["--help"]: print(usage)
    case ["--version"]: print("poros 1.0.2")
    case ["quit"]: try quit(pairedApp())
    case ["integration", "install", "yazi"], ["integration", "doctor", "yazi"]:
        do {
            let integration = try YaziIntegration(app: pairedApp())
            let success = try args[1] == "install" ? integration.install() : integration.doctor()
            if !success { exit(Failure.rejected.rawValue) }
        } catch {
            let message = (error as? ServiceError)?.rawValue ?? error.localizedDescription
            fputs("poros: integration: \(message)\n", stderr)
            exit(Failure.unavailable.rawValue)
        }
    default:
        if args.first == "integration" { throw Failure.usage }
        if args.first == "add" {
            stdinName = try Request.parseStdinName(args.dropFirst())
            if args == ["add", "--stdin0"] {
                rawPaths = try readPaths()
            } else if stdinName == nil {
                rawPaths = try Request.parseAddOperands(args.dropFirst())
            }
            let sources = stdinName != nil ? [] : try SpoolStager.openAndValidateSources(rawPaths, cwd: cwd, policy: .defaultPolicy)
            let app: URL
            let endpoint: Endpoint
            do {
                app = try pairedApp()
                endpoint = try Endpoint()
            } catch {
                for src in sources { close(src.fd) }
                throw error
            }
            let batch: SpoolStager.PreparedBatch
            if let stdinName {
                batch = try SpoolStager.stageStream(STDIN_FILENO, filename: stdinName, layout: endpoint.layout)
            } else {
                batch = try SpoolStager.stageBatch(sources: sources, layout: endpoint.layout, policy: .defaultPolicy)
            }
            let request = try Request(op: .add, batchId: batch.batchId, objects: batch.refs)
            do {
                _ = try endpoint.send(request, verify: { try verify($0, app: app) }, launch: { try launch(app) })
                batch.cleanup()
            } catch Failure.unknown {
                // Reply lost: GUI may have committed or still be validating; leave staging cleanup to GC.
                batch.releaseLockOnly()
                throw Failure.unknown
            } catch let pathError as PathFailure {
                batch.cleanup()
                let mappedIndex = batch.operandIndices.indices.contains(pathError.index)
                    ? batch.operandIndices[pathError.index] : pathError.index
                throw PathFailure(failure: pathError.failure, index: mappedIndex, timedOut: pathError.timedOut)
            } catch {
                batch.cleanup()
                throw error
            }
        } else if args.first == "put" {
            let (selection, directory, directoryName) = try putArguments(args.dropFirst(), cwd: cwd)
            let request = try Request(op: .put, selection: selection)
            let app = try pairedApp()
            _ = try Endpoint().send(
                request,
                verify: { try verify($0, app: app) },
                consumeFiles: { files in
                    print(try json(Put.copy(files, to: directory, asDirectory: directoryName)))
                },
                launch: { try launch(app) }
            )
        } else {
            let detailed = args.count == 2 && args.last == "--json"
            let request = try Request(nonAddArguments: args)
            let app = try pairedApp()
            let reply = try Endpoint().send(request, verify: { try verify($0, app: app) }, launch: { try launch(app) })
            switch request.op {
            case .list:
                if args.last == "--numbered" {
                    for (index, item) in reply.items.enumerated() {
                        print("\(index + 1)  \(try json(item.name))")
                    }
                } else if detailed {
                    print(try json(reply.items))
                } else {
                    print(try json(reply.items.map(\.name)))
                }
            case .status:
                let state = reply.running ? "running" : "stopped"
                print(detailed ? try json(Status(state: state, count: reply.count)) : "\(state) \(reply.count)")
            default:
                break
            }
        }
    }
} catch {
    let pathError = error as? PathFailure
    let putError = error as? PutError
    let failure = putError?.code ?? pathError?.failure ?? (error as? Failure) ?? .unavailable
    var message = (error as? ServiceError)?.rawValue ?? failure.message
    if operation == "put" && failure == .missing { message = "Shelf is empty or a selected entry is absent." }
    if let putError {
        message = putError.message
        if let name = putError.name { message += " " + name.debugDescription }
        if !putError.completed.isEmpty {
            message += " Completed files: " + ((try? json(putError.completed)) ?? putError.completed.debugDescription)
        }
    }
    if stdinName != nil && failure == .rejected {
        message = "Standard input is empty, exceeds 128 MiB, or does not fit in the spool."
    }
    if stdinName != nil && failure == .denied { message = "Cannot read standard input." }
    if operation == "remove" && failure == .missing { message = "Unknown shelf ID." }
    if let pathError {
        if pathError.timedOut { message += " (timed out waiting for folder permission)" }
        if rawPaths.indices.contains(pathError.index) {
            let raw = rawPaths[pathError.index]
            let abs = raw.hasPrefix("/") ? raw : (cwd + "/" + raw)
            message += " " + abs.unicodeScalars.map { $0.escaped(asASCII: true) }.joined()
        }
    }
    fputs("poros: \(operation): \(message)\n", stderr)
    exit(failure.rawValue)
}
