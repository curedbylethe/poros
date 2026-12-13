import AppKit
import PorosCore

let usage = """
poros add [--] PATH...
poros list              Print a JSON array of paths
poros clear
poros --help | --version
"""

func launch() throws {
    let app = Bundle.main.executableURL!.resolvingSymlinksInPath()
        .deletingLastPathComponent().appendingPathComponent("ClipScylf.app")
    guard Bundle(url: app)?.bundleIdentifier == "local.poros" else { throw Failure.unavailable }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.addsToRecentItems = false
    config.createsNewApplicationInstance = false
    NSWorkspace.shared.openApplication(at: app, configuration: config) { _, _ in }
}

do {
    let args = try (1..<Int(CommandLine.argc)).map { index -> String in
        guard let arg = String(validatingUTF8: CommandLine.unsafeArgv[index]!) else { throw Failure.usage }
        return arg
    }
    switch args {
    case ["--help"]: print(usage)
    case ["--version"]: print("poros 0.1")
    default:
        let request = try Request(args)
        let reply = try Endpoint().send(request, launch: launch)
        if request.op == .list {
            print(String(decoding: try JSONEncoder().encode(reply.paths), as: UTF8.self))
        }
    }
} catch {
    let failure = error as? Failure ?? .unavailable
    fputs("poros: \(failure.message)\n", stderr)
    exit(failure.rawValue)
}
