import AppKit
import CryptoKit
import Darwin
import Foundation

func describe(_ path: String) -> String {
    let url = URL(fileURLWithPath: path)
    let fm = FileManager.default
    var lines: [String] = []
    lines.append("path=\(path)")
    lines.append("fileExists=\(fm.fileExists(atPath: path))")
    var st = stat()
    if lstat(path, &st) == 0 {
        lines.append("lstat mode=\(String(st.st_mode, radix: 8)) ino=\(st.st_ino) size=\(st.st_size)")
    } else {
        lines.append("lstat errno=\(errno) \(String(cString: strerror(errno)))")
    }
    lines.append("fmIsReadable=\(fm.isReadableFile(atPath: path))")
    let readable = access(path, R_OK)
    let accessErrno = errno
    lines.append("access(R_OK)=\(readable) errno=\(readable == 0 ? 0 : accessErrno)")
    let fd = open(path, O_RDONLY | O_CLOEXEC)
    if fd >= 0 {
        var buf = [UInt8](repeating: 0, count: 4096)
        let count = read(fd, &buf, buf.count)
        if count >= 0 {
            let data = Data(buf.prefix(count))
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            lines.append("posixOpenRead ok len=\(count) sha256=\(digest)")
        } else {
            lines.append("posixOpenRead ok read errno=\(errno) \(String(cString: strerror(errno)))")
        }
        close(fd)
    } else {
        let openErrno = errno
        lines.append("posixOpenRead error errno=\(openErrno) \(String(cString: strerror(openErrno)))")
    }
    let scoped = url.startAccessingSecurityScopedResource()
    lines.append("startAccessingSecurityScopedResource=\(scoped)")
    var isDir: ObjCBool = false
    if fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
        do {
            let children = try fm.contentsOfDirectory(atPath: path)
            lines.append("dir children=\(children.count) names=\(children)")
            for child in children {
                let cp = path + "/" + child
                do {
                    let data = try Data(contentsOf: URL(fileURLWithPath: cp))
                    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    lines.append("child \(child) read ok len=\(data.count) sha256=\(digest)")
                } catch { lines.append("child \(child) read error=\(error)") }
            }
        } catch { lines.append("dir list error=\(error)") }
    } else {
    do {
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        lines.append("read ok len=\(data.count) sha256=\(digest)")
    } catch {
        lines.append("read error=\(error) errno=\((error as NSError).code)")
    }
    }
    if scoped { url.stopAccessingSecurityScopedResource() }
    do {
        let data = try Data(contentsOf: url)
        lines.append("afterStop read ok len=\(data.count)")
    } catch {
        lines.append("afterStop read error=\(error) errno=\((error as NSError).code)")
    }
    let container = NSHomeDirectory()
    var homeInfo = stat()
    lstat(container, &homeInfo)
    lines.append("containerHome=\(container) temp=\(NSTemporaryDirectory())")
    _ = homeInfo
    return lines.joined(separator: "\n") + "\n"
}

func saveBookmark(_ url: URL, name: String) -> String {
    do {
        let bookmark = try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        let path = NSHomeDirectory() + "/Documents/" + name
        try bookmark.write(to: URL(fileURLWithPath: path))
        return "bookmark ok bytes=\(bookmark.count) saved=\(path)"
    } catch {
        return "bookmark error=\(error) errno=\((error as NSError).code)"
    }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--send"), i + 2 < args.count {
    let app = URL(fileURLWithPath: args[i + 1])
    let urls = args.dropFirst(i + 2).map { URL(fileURLWithPath: $0) }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.addsToRecentItems = false
    config.allowsRunningApplicationSubstitution = false
    let sem = DispatchSemaphore(value: 0)
    NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: config) { apps, error in
        print("send result bundle=\(apps?.bundleIdentifier ?? "nil") error=\(String(describing: error))")
        sem.signal()
    }
    if sem.wait(timeout: .now() + 5) != .success { print("send timeout") }
    exit(0)
}
if let i = args.firstIndex(of: "--read"), i + 1 < args.count {
    let text = describe(args[i + 1])
    print(text); fflush(stdout); exit(0)
}
if let i = args.firstIndex(of: "--resolve"), i + 1 < args.count {
    var lines: [String] = []
    do {
        let bookmark = try Data(contentsOf: URL(fileURLWithPath: args[i + 1]))
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale)
        lines.append("resolve ok stale=\(stale)")
        lines.append(describe(url.path))
    } catch {
        lines.append("resolve error=\(error) errno=\((error as NSError).code)")
    }
    print(lines.joined(separator: "\n")); fflush(stdout); exit(0)
}
if let i = args.firstIndex(of: "--serve"), i + 1 < args.count {
    let p = args[i + 1]
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    unlink(p)
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    let fits = p.utf8.count < MemoryLayout.size(ofValue: addr.sun_path)
    if fits { withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: p.utf8) } }
    let bindResult: Int32 = fits ? withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } } : -1
    print("bind \(p) => \(bindResult) errno=\(bindResult == 0 ? 0 : errno)")
    fflush(stdout)
    guard bindResult == 0, chmod(p, 0o600) == 0, listen(fd, 1) == 0 else { exit(1) }
    let client = accept(fd, nil, nil)
    var buf = [UInt8](repeating: 0, count: 128)
    let n = client >= 0 ? read(client, &buf, buf.count) : -1
    if n > 0, let text = String(bytes: buf[0..<n], encoding: .utf8) {
        print("received \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        let reply = "pong:" + text.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        _ = reply.withCString { write(client, $0, strlen($0)) }
    }
    close(client); close(fd); unlink(p)
    fflush(stdout); exit(0)
}
if args.contains("--ipc") {
    var lines: [String] = []
    var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
    let count = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
    lines.append("confstr=\(count>0 ? String(cString: buffer) : "error")")
    let paths = [
        NSHomeDirectory() + "/tmp/ipc-probe",
        String(cString: buffer) + "/poros-probe-ipc"
    ]
    for p in paths {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        unlink(p)
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let ok = p.utf8.count < MemoryLayout.size(ofValue: addr.sun_path)
        if ok { withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: p.utf8) } }
        var result: Int32 = -1
        if ok {
            result = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        }
        lines.append("bind \(p) => \(result) errno=\(result == 0 ? 0 : errno)")
        close(fd)
    }
    if let i = args.firstIndex(of: "--ipc"), i + 1 < args.count, args[i + 1] == "group" {
        let group = "group.org.poros.AuthorityProbe"
        let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        lines.append("groupContainer=\(url?.path ?? "nil")")
        if let url {
            let probe = url.appendingPathComponent("probe.txt")
            do { try "group".write(to: probe, atomically: true, encoding: .utf8); lines.append("groupWrite ok") }
            catch { lines.append("groupWrite error=\(error)") }
        }
    }
    print(lines.joined(separator: "\n")); fflush(stdout); exit(0)
}

func nowStamp() -> String {
    String(format: "%.3f", Date().timeIntervalSince1970)
}

func probeLogPath() -> String {
    if let path = ProcessInfo.processInfo.environment["PROBE_LOG"] {
        return path
    }
    let sandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    return sandboxed ? NSHomeDirectory() + "/probe.log" : "/private/tmp/poros-authority-probe/probe.log"
}

final class DragView: NSView, NSDraggingSource {
    let url: URL
    let onLog: (String) -> Void

    init(url: URL, frame: NSRect, onLog: @escaping (String) -> Void) {
        self.url = url
        self.onLog = onLog
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setStroke()
        bounds.frame()
        let text = "Drag \(url.lastPathComponent)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13),
            .foregroundColor: NSColor.labelColor,
        ]
        text.draw(at: NSPoint(x: 12, y: max(4, (bounds.height - 16) / 2)), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        onLog("event=drag_start ts=\(nowStamp()) pid=\(getpid()) path=\(url.path)\n")
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds.insetBy(dx: 8, dy: 8), contents: NSWorkspace.shared.icon(forFile: url.path))
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onLog("event=drag_end ts=\(nowStamp()) pid=\(getpid()) path=\(url.path) operation=\(operation.rawValue)\n")
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let launchTargets: [String]
    let watch: Bool
    let dragMode: Bool
    let replyMode: String
    var dragPanel: NSPanel?
    var heldScopes: [URL] = []

    override init() {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--launch-check") {
            launchTargets = Array(arguments.dropFirst(index + 1))
        } else {
            launchTargets = []
        }
        watch = arguments.contains("--watch")
        dragMode = arguments.contains("--drag")
        if let index = arguments.firstIndex(of: "--reply"), index + 1 < arguments.count {
            replyMode = arguments[index + 1]
        } else {
            replyMode = "success"
        }
        super.init()
    }

    func showDragPanel(urls: [URL]) {
        guard dragMode else { return }
        for url in heldScopes { url.stopAccessingSecurityScopedResource() }
        heldScopes = urls.filter { $0.startAccessingSecurityScopedResource() }
        let panel = dragPanel ?? NSPanel(
            contentRect: NSRect(x: 80, y: 80, width: 420, height: 180),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "Poros Authority Drag Probe"
        panel.level = .floating
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        for url in urls {
            let view = DragView(url: url, frame: NSRect(x: 0, y: 0, width: 390, height: 40)) { [weak self] text in
                self?.append(text)
            }
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalToConstant: 390).isActive = true
            view.heightAnchor.constraint(equalToConstant: 40).isActive = true
            stack.addArrangedSubview(view)
        }
        panel.contentView = stack
        panel.setContentSize(NSSize(width: 420, height: max(90, 60 + 48 * urls.count)))
        panel.orderFrontRegardless()
        dragPanel = panel
        append("event=drag_panel ts=\(nowStamp()) pid=\(getpid()) count=\(urls.count) active=\(NSApp.isActive) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")\n")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        var text = "event=launch ts=\(nowStamp()) pid=\(getpid()) active=\(NSApp.isActive) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")\n"
        if launchTargets.isEmpty {
            text += describe("/private/tmp/poros-authority-probe/fixture.txt")
        } else {
            for path in launchTargets {
                text += describe(path) + "\n"
            }
        }
        append(text + "---\n")
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        var text = "event=open ts=\(nowStamp()) pid=\(getpid()) count=\(urls.count) active=\(NSApp.isActive) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")\n"
        for (index, url) in urls.enumerated() {
            text += describe(url.path) + "\n"
            text += saveBookmark(url, name: "bookmark-\(index).bin") + "\n"
        }
        showDragPanel(urls: urls)
        switch replyMode {
        case "none":
            text += "reply=skipped\n"
        case "failure":
            NSApp.reply(toOpenOrPrint: .failure)
            text += "reply=failure ts=\(nowStamp())\n"
        case "cancel":
            NSApp.reply(toOpenOrPrint: .cancel)
            text += "reply=cancel ts=\(nowStamp())\n"
        default:
            NSApp.reply(toOpenOrPrint: .success)
            text += "reply=success ts=\(nowStamp())\n"
        }
        append(text + "---\n")
        if watch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                var delayed = "event=delayed ts=\(nowStamp()) pid=\(getpid()) count=\(urls.count)\n"
                for url in urls { delayed += describe(url.path) + "\n" }
                self.append(delayed + "---\n")
            }
        }
    }

    func append(_ text: String) {
        let log = probeLogPath()
        let directory = URL(fileURLWithPath: log).deletingLastPathComponent().path
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: log) {
            FileManager.default.createFile(atPath: log, contents: nil)
        }
        if let handle = FileHandle(forWritingAtPath: log) {
            handle.seekToEndOfFile()
            handle.write(Data(text.utf8))
            handle.closeFile()
        }
        FileHandle.standardOutput.write(Data(text.utf8))
    }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
