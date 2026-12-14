import AppKit
import Foundation

func frontmost() -> String {
    let app = NSWorkspace.shared.frontmostApplication
    return "\(app?.bundleIdentifier ?? "nil"):\(app?.processIdentifier ?? -1)"
}

func stamp() -> String {
    String(format: "%.3f", Date().timeIntervalSince1970)
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    print("usage: launcher launch <app> [args...] | send <app> <url>...")
    exit(2)
}
let mode = args[1]
let appURL = URL(fileURLWithPath: args[2])
let config = NSWorkspace.OpenConfiguration()
config.activates = false
config.addsToRecentItems = false
config.allowsRunningApplicationSubstitution = false

let semaphore = DispatchSemaphore(value: 0)
print("ts=\(stamp()) frontmost_before=\(frontmost())")
switch mode {
case "launch":
    config.arguments = Array(args.dropFirst(3))
    print("ts=\(stamp()) launch app=\(appURL.path) args=\(config.arguments)")
    NSWorkspace.shared.openApplication(at: appURL, configuration: config) { app, error in
        print("ts=\(stamp()) launch_result pid=\(app?.processIdentifier ?? -1) bundle=\(app?.bundleURL?.path ?? "nil") error=\(String(describing: error))")
        semaphore.signal()
    }
case "send":
    let urls = args.dropFirst(3).map { URL(fileURLWithPath: $0) }
    print("ts=\(stamp()) send app=\(appURL.path) urls=\(urls.map(\.path))")
    NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: config) { app, error in
        print("ts=\(stamp()) send_result pid=\(app?.processIdentifier ?? -1) bundle=\(app?.bundleURL?.path ?? "nil") error=\(String(describing: error))")
        semaphore.signal()
    }
default:
    print("unknown mode \(mode)")
    exit(2)
}
if semaphore.wait(timeout: .now() + 5) != .success {
    print("ts=\(stamp()) timeout")
    exit(1)
}
Thread.sleep(forTimeInterval: 1.0)
print("ts=\(stamp()) frontmost_after=\(frontmost())")
