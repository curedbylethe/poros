import AppKit
import Combine
import Darwin
import Foundation
import QuartzCore

private let maxShelfEntries = 20
private let defaultMaxTotalBytes: UInt64 = 1024 * 1024 * 1024
private let defaultRetentionSeconds: TimeInterval = 30.0

struct ShelfObject: Identifiable, Equatable {
    let id: UUID
    let filename: String
    let stagedURL: URL
    let dev: dev_t
    let ino: ino_t
    let birth: timespec
    let size: UInt64
    let method: String
    var activeDrags: Int = 0
    var lastDragEndedAt: Date?

    static func == (lhs: ShelfObject, rhs: ShelfObject) -> Bool {
        lhs.id == rhs.id
    }
}

struct RetiredObject {
    let id: UUID
    let filename: String
    let size: UInt64
    let retiredAt: Date
    var activeDrags: Int
    var lastDragEndedAt: Date?
}

struct ValidatedCandidate {
    let ref: StagedRef
    let meta: VerifiedObjectMeta
}

func nowStamp() -> String {
    String(format: "%.3f", Date().timeIntervalSince1970)
}

func envUInt64(_ key: String, defaultValue: UInt64) -> UInt64 {
    if let raw = ProcessInfo.processInfo.environment[key], let val = UInt64(raw) {
        return val
    }
    return defaultValue
}

func envRetentionSeconds() -> TimeInterval {
    if let raw = ProcessInfo.processInfo.environment["SPOOL_PROBE_RETENTION_MS"], let ms = Double(raw) {
        return max(0.0, ms / 1000.0)
    }
    return defaultRetentionSeconds
}

final class SpoolShelf: ObservableObject {
    @Published private(set) var items: [ShelfObject] = []
    private var retired: [UUID: RetiredObject] = [:]

    let paths: SpoolPaths
    let maxTotalBytes: UInt64
    let retentionSeconds: TimeInterval
    let enableTestOps: Bool

    var onVisibility: ((Bool) -> Void)?
    var onNewItems: (() -> Void)?

    init(paths: SpoolPaths) {
        self.paths = paths
        self.maxTotalBytes = envUInt64("SPOOL_PROBE_MAX_BYTES", defaultValue: defaultMaxTotalBytes)
        self.retentionSeconds = envRetentionSeconds()
        self.enableTestOps = ProcessInfo.processInfo.environment["SPOOL_PROBE_ENABLE_TEST_OPS"] == "1"
    }

    func log(_ message: String) {
        let line = "\(nowStamp()) \(message)\n"
        let fd = open(paths.logPath, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0o600)
        if fd >= 0 {
            _ = line.withCString { Darwin.write(fd, $0, strlen($0)) }
            close(fd)
        }
    }

    func activeBytes() -> UInt64 {
        items.reduce(0) { $0 + $1.size }
    }

    func retiredBytes() -> UInt64 {
        retired.values.reduce(0) { $0 + $1.size }
    }

    func physicalObjectDirCount() -> Int {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: paths.objectsDir) else {
            return 0
        }
        return entries.filter { !$0.hasPrefix(".") }.count
    }

    func startupRecovery() {
        var sweptStaging = 0
        var sweptObjects = 0

        if let (stagingFD, _) = try? openVerifiedDir(path: paths.stagingDir) {
            defer { close(stagingFD) }
            let scanFD = dup(stagingFD)
            if scanFD >= 0, let dir = fdopendir(scanFD) {
                while let entry = readdir(dir) {
                    let name = withUnsafePointer(to: &entry.pointee.d_name) {
                        $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
                    }
                    if name == "." || name == ".." { continue }
                    let lockFD = openat(stagingFD, name + "/.lock", O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
                    if lockFD >= 0 {
                        if flock(lockFD, LOCK_EX | LOCK_NB) == 0 {
                            close(lockFD)
                            removeDirTreeSafely(parentFD: stagingFD, name: name)
                            sweptStaging += 1
                        } else {
                            close(lockFD)
                        }
                    } else {
                        removeDirTreeSafely(parentFD: stagingFD, name: name)
                        sweptStaging += 1
                    }
                }
                closedir(dir)
            } else if scanFD >= 0 {
                close(scanFD)
            }
        }

        if let (objectsFD, _) = try? openVerifiedDir(path: paths.objectsDir) {
            defer { close(objectsFD) }
            let scanFD = dup(objectsFD)
            if scanFD >= 0, let dir = fdopendir(scanFD) {
                while let entry = readdir(dir) {
                    let name = withUnsafePointer(to: &entry.pointee.d_name) {
                        $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
                    }
                    if name == "." || name == ".." { continue }
                    removeDirTreeSafely(parentFD: objectsFD, name: name)
                    sweptObjects += 1
                }
                closedir(dir)
            } else if scanFD >= 0 {
                close(scanFD)
            }
        }

        log("event=startup_sweep swept_staging=\(sweptStaging) swept_objects=\(sweptObjects)")
    }

    func sweepStagingOrphans() {
        guard let (stagingFD, _) = try? openVerifiedDir(path: paths.stagingDir) else { return }
        defer { close(stagingFD) }
        let scanFD = dup(stagingFD)
        guard scanFD >= 0, let dir = fdopendir(scanFD) else {
            if scanFD >= 0 { close(scanFD) }
            return
        }
        defer { closedir(dir) }

        while let entry = readdir(dir) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
            }
            if name == "." || name == ".." { continue }
            let lockFD = openat(stagingFD, name + "/.lock", O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            if lockFD >= 0 {
                if flock(lockFD, LOCK_EX | LOCK_NB) == 0 {
                    close(lockFD)
                    removeDirTreeSafely(parentFD: stagingFD, name: name)
                    log("event=staging_orphan_swept dir=\(name)")
                } else {
                    close(lockFD)
                }
            } else {
                removeDirTreeSafely(parentFD: stagingFD, name: name)
                log("event=staging_orphan_swept dir=\(name)")
            }
        }
    }

    func sweepRetired(now: Date = Date()) {
        guard let (objectsFD, _) = try? openVerifiedDir(path: paths.objectsDir) else { return }
        defer { close(objectsFD) }

        let keys = Array(retired.keys)
        for id in keys {
            guard let entry = retired[id], entry.activeDrags == 0 else { continue }
            let anchor = max(entry.retiredAt, entry.lastDragEndedAt ?? .distantPast)
            if now.timeIntervalSince(anchor) >= retentionSeconds {
                removeDirTreeSafely(parentFD: objectsFD, name: id.uuidString)
                retired.removeValue(forKey: id)
                log("event=physical_delete id=\(id.uuidString) filename=\(entry.filename) size=\(entry.size)")
            }
        }
    }

    func validateBatchOffMain(batchId: UUID, refs: [StagedRef]) throws -> [ValidatedCandidate] {
        let (stagingFD, stagingDev) = try openVerifiedDir(path: paths.stagingDir)
        defer { close(stagingFD) }

        let batchFD = try openVerifiedSubdir(parentFD: stagingFD, name: batchId.uuidString, expectedDev: stagingDev)
        defer { close(batchFD) }

        var seenIds = Set<UUID>()
        var results: [ValidatedCandidate] = []
        for ref in refs {
            guard seenIds.insert(ref.objectId).inserted else {
                throw SpoolFailure.rejected
            }
            let objFD = try openVerifiedSubdir(parentFD: batchFD, name: ref.objectId.uuidString, expectedDev: stagingDev)
            defer { close(objFD) }
            let meta = try verifyStagedObject(
                dirFD: objFD,
                filename: ref.filename,
                expectedSize: ref.size,
                expectedDev: stagingDev
            )
            results.append(ValidatedCandidate(ref: ref, meta: meta))
        }
        return results
    }

    func commitAdd(batchId: UUID, candidates: [ValidatedCandidate]) throws -> SpoolReply {
        sweepRetired()
        sweepStagingOrphans()

        let batchBytes = candidates.reduce(UInt64(0)) { $0 + $1.meta.size }
        let currentUsed = activeBytes() + retiredBytes()
        let (projected, overflow) = currentUsed.addingReportingOverflow(batchBytes)
        guard !overflow, projected <= maxTotalBytes else {
            log("event=quota_reject active=\(activeBytes()) retired=\(retiredBytes()) batch=\(batchBytes) max=\(maxTotalBytes)")
            throw SpoolFailure.rejected
        }

        let (stagingFD, stagingDev) = try openVerifiedDir(path: paths.stagingDir)
        defer { close(stagingFD) }
        let (objectsFD, objectsDev) = try openVerifiedDir(path: paths.objectsDir, expectedDev: stagingDev)
        defer { close(objectsFD) }

        let batchFD = try openVerifiedSubdir(parentFD: stagingFD, name: batchId.uuidString, expectedDev: stagingDev)
        defer { close(batchFD) }

        // Atomically move each validated object directory from staging/<batch>/ to objects/.
        var movedIds: [UUID] = []
        for c in candidates {
            let name = c.ref.objectId.uuidString
            let rc = name.withCString { cName in
                renameat(batchFD, cName, objectsFD, cName)
            }
            if rc != 0 {
                // Roll back any already-moved directories back to batchFD.
                for prev in movedIds.reversed() {
                    let prevName = prev.uuidString
                    _ = prevName.withCString { cPrev in
                        renameat(objectsFD, cPrev, batchFD, cPrev)
                    }
                }
                throw SpoolFailure.unavailable
            }
            movedIds.append(c.ref.objectId)
        }

        // Remove empty staging batch directory and its .lock
        removeDirTreeSafely(parentFD: stagingFD, name: batchId.uuidString)

        var newObjects: [ShelfObject] = []
        for c in candidates {
            let objDir = URL(fileURLWithPath: paths.objectsDir, isDirectory: true)
                .appendingPathComponent(c.ref.objectId.uuidString, isDirectory: true)
            let stagedURL = objDir.appendingPathComponent(c.ref.filename, isDirectory: false)
            // Verify moved object still matches metadata in objects/
            let objFD = try openVerifiedSubdir(parentFD: objectsFD, name: c.ref.objectId.uuidString, expectedDev: objectsDev)
            defer { close(objFD) }
            let verified = try verifyStagedObject(
                dirFD: objFD,
                filename: c.ref.filename,
                expectedSize: c.meta.size,
                expectedDev: objectsDev
            )
            newObjects.append(ShelfObject(
                id: c.ref.objectId,
                filename: c.ref.filename,
                stagedURL: stagedURL,
                dev: verified.dev,
                ino: verified.ino,
                birth: verified.birth,
                size: verified.size,
                method: c.ref.method
            ))
            log("event=admit id=\(c.ref.objectId.uuidString) filename=\(c.ref.filename) size=\(verified.size) method=\(c.ref.method)")
        }

        var combined = newObjects + items
        if combined.count > maxShelfEntries {
            let evicted = combined.dropFirst(maxShelfEntries)
            let now = Date()
            for item in evicted {
                retireItem(item, at: now, reason: "evict")
            }
            combined = Array(combined.prefix(maxShelfEntries))
        }
        items = combined
        onNewItems?()
        return makeStatusReply()
    }

    private func retireItem(_ item: ShelfObject, at date: Date, reason: String) {
        retired[item.id] = RetiredObject(
            id: item.id,
            filename: item.filename,
            size: item.size,
            retiredAt: date,
            activeDrags: item.activeDrags,
            lastDragEndedAt: item.lastDragEndedAt
        )
        log("event=retire reason=\(reason) id=\(item.id.uuidString) filename=\(item.filename) active_drags=\(item.activeDrags)")
    }

    func removeItem(_ id: UUID) -> Bool {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return false }
        let item = items.remove(at: idx)
        retireItem(item, at: Date(), reason: "remove")
        return true
    }

    func clear() {
        let now = Date()
        for item in items {
            retireItem(item, at: now, reason: "clear")
        }
        items = []
    }

    func noteDragStart(ids: [UUID]) {
        for id in ids {
            if let idx = items.firstIndex(where: { $0.id == id }) {
                items[idx].activeDrags += 1
                log("event=drag_start id=\(id.uuidString) active_drags=\(items[idx].activeDrags)")
            } else if var r = retired[id] {
                r.activeDrags += 1
                retired[id] = r
                log("event=drag_start_retired id=\(id.uuidString) active_drags=\(r.activeDrags)")
            }
        }
    }

    func noteDragEnd(ids: [UUID], operation: NSDragOperation) {
        let now = Date()
        for id in ids {
            if let idx = items.firstIndex(where: { $0.id == id }) {
                items[idx].activeDrags = max(0, items[idx].activeDrags - 1)
                items[idx].lastDragEndedAt = now
                log("event=drag_end id=\(id.uuidString) op=\(operation.rawValue) active_drags=\(items[idx].activeDrags)")
            } else if var r = retired[id] {
                r.activeDrags = max(0, r.activeDrags - 1)
                r.lastDragEndedAt = now
                retired[id] = r
                log("event=drag_end_retired id=\(id.uuidString) op=\(operation.rawValue) active_drags=\(r.activeDrags)")
            }
        }
    }

    func canOffer(_ candidates: [ShelfObject]) -> Bool {
        guard !candidates.isEmpty else { return false }
        guard let (objectsFD, objectsDev) = try? openVerifiedDir(path: paths.objectsDir) else { return false }
        defer { close(objectsFD) }

        for obj in candidates {
            guard let objFD = try? openVerifiedSubdir(parentFD: objectsFD, name: obj.id.uuidString, expectedDev: objectsDev),
                  let meta = try? verifyStagedObject(dirFD: objFD, filename: obj.filename, expectedSize: obj.size, expectedDev: objectsDev) else {
                closeIfNeeded(obj: obj)
                return false
            }
            close(objFD)
            guard meta.dev == obj.dev,
                  meta.ino == obj.ino,
                  meta.birth.tv_sec == obj.birth.tv_sec,
                  meta.birth.tv_nsec == obj.birth.tv_nsec else {
                return false
            }
        }
        return true
    }

    private func closeIfNeeded(obj: ShelfObject) {
        log("event=offer_invalid id=\(obj.id.uuidString) filename=\(obj.filename)")
    }

    func makeStatusReply() -> SpoolReply {
        SpoolReply(
            count: items.count,
            activeBytes: activeBytes(),
            retiredCount: retired.count,
            retiredBytes: retiredBytes(),
            physicalObjectDirs: physicalObjectDirCount()
        )
    }

    func handleRequest(_ request: SpoolRequest, preValidated: [ValidatedCandidate]?) throws -> SpoolReply {
        switch request.op {
        case .status:
            return makeStatusReply()
        case .list:
            var reply = makeStatusReply()
            reply.ids = items.map(\.id)
            reply.filenames = items.map(\.filename)
            reply.stagedPaths = items.map { $0.stagedURL.path }
            reply.methods = items.map(\.method)
            reply.sizes = items.map(\.size)
            return reply
        case .show:
            onVisibility?(true)
            return makeStatusReply()
        case .hide:
            onVisibility?(false)
            return makeStatusReply()
        case .clear:
            clear()
            return makeStatusReply()
        case .remove:
            guard let id = request.id, removeItem(id) else {
                return SpoolReply(error: .missing)
            }
            return makeStatusReply()
        case .gc:
            sweepRetired()
            sweepStagingOrphans()
            return makeStatusReply()
        case .add:
            guard let batchId = request.batchId, let preValidated else {
                throw SpoolFailure.rejected
            }
            return try commitAdd(batchId: batchId, candidates: preValidated)
        case .debugDragStart:
            guard enableTestOps, let id = request.id else { throw SpoolFailure.rejected }
            guard items.contains(where: { $0.id == id }) || retired[id] != nil else {
                return SpoolReply(error: .missing)
            }
            noteDragStart(ids: [id])
            return makeStatusReply()
        case .debugDragEnd:
            guard enableTestOps, let id = request.id else { throw SpoolFailure.rejected }
            noteDragEnd(ids: [id], operation: .copy)
            return makeStatusReply()
        }
    }
}

final class SpoolDragRowView: NSView, NSDraggingSource {
    let item: ShelfObject
    weak var shelf: SpoolShelf?
    var onRemove: () -> Void
    private var activeSessionIds: [UUID] = []

    init(item: ShelfObject, shelf: SpoolShelf, frame: NSRect, onRemove: @escaping () -> Void) {
        self.item = item
        self.shelf = shelf
        self.onRemove = onRemove
        super.init(frame: frame)
        wantsLayer = true

        let btn = NSButton(title: "×", target: self, action: #selector(removeClicked))
        btn.bezelStyle = .inline
        btn.translatesAutoresizingMaskIntoConstraints = false
        addSubview(btn)
        NSLayoutConstraint.activate([
            btn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            btn.centerYAnchor.constraint(equalTo: centerYAnchor),
            btn.widthAnchor.constraint(equalToConstant: 24),
        ])
    }

    required init?(coder: NSCoder) { nil }

    @objc private func removeClicked() {
        onRemove()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setStroke()
        NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)).stroke()

        let label = "\(item.filename)  (\(item.method), \(item.size) B)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.labelColor,
        ]
        label.draw(in: NSRect(x: 10, y: 8, width: bounds.width - 44, height: 18), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        guard let shelf, shelf.canOffer([item]) else {
            NSSound.beep()
            return
        }
        let dragItem = NSDraggingItem(pasteboardWriter: item.stagedURL as NSURL)
        dragItem.setDraggingFrame(
            NSRect(x: 8, y: 4, width: 120, height: 28),
            contents: NSWorkspace.shared.icon(forFile: item.stagedURL.path)
        )
        activeSessionIds = [item.id]
        shelf.noteDragStart(ids: activeSessionIds)
        beginDraggingSession(with: [dragItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        shelf?.noteDragEnd(ids: activeSessionIds, operation: operation)
        activeSessionIds = []
    }
}

final class SpoolDragAllView: NSView, NSDraggingSource {
    weak var shelf: SpoolShelf?
    private var activeSessionIds: [UUID] = []

    init(shelf: SpoolShelf, frame: NSRect) {
        self.shelf = shelf
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.selectedContentBackgroundColor.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        let count = shelf?.items.count ?? 0
        let title = count == 0 ? "Shelf empty" : "Drag All (\(count))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 13),
            .foregroundColor: NSColor.labelColor,
        ]
        title.draw(at: NSPoint(x: 12, y: 10), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        guard let shelf else { return }
        let snapshot = shelf.items
        guard shelf.canOffer(snapshot) else {
            NSSound.beep()
            return
        }
        let icon = NSImage(systemSymbolName: "tray.full.fill", accessibilityDescription: "SpoolProbe")
        let draggingItems = snapshot.enumerated().map { idx, obj -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: obj.stagedURL as NSURL)
            if idx == 0 {
                item.setDraggingFrame(NSRect(x: 8, y: 4, width: 48, height: 48), contents: icon)
            } else {
                item.setDraggingFrame(NSRect(x: 8, y: 4, width: 1, height: 1), contents: NSImage(size: NSSize(width: 1, height: 1)))
            }
            return item
        }
        activeSessionIds = snapshot.map(\.id)
        shelf.noteDragStart(ids: activeSessionIds)
        beginDraggingSession(with: draggingItems, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        shelf?.noteDragEnd(ids: activeSessionIds, operation: operation)
        activeSessionIds = []
    }
}

final class SpoolAppDelegate: NSObject, NSApplicationDelegate {
    var shelf: SpoolShelf!
    var panel: NSPanel!
    var stackView: NSStackView!
    var headerDragAll: SpoolDragAllView!
    private var listener: SpoolListener?
    private var gcTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let paths = try SpoolPaths()
            try paths.ensureLayout()
            let endpoint = try SpoolEndpoint(paths: paths)
            shelf = SpoolShelf(paths: paths)
            shelf.startupRecovery()
            setupPanel()
            wireShelf()

            let dropReply = ProcessInfo.processInfo.environment["SPOOL_PROBE_DROP_REPLY"] == "1"
            listener = try SpoolListener(
                endpoint: endpoint,
                onAccept: { _, req in dropReply && req.op == .add }
            ) { [shelf] request in
                var preValidated: [ValidatedCandidate]?
                if request.op == .add {
                    guard let batchId = request.batchId, let refs = request.objects else {
                        throw SpoolFailure.rejected
                    }
                    preValidated = try shelf!.validateBatchOffMain(batchId: batchId, refs: refs)
                }
                return try DispatchQueue.main.sync {
                    try shelf!.handleRequest(request, preValidated: preValidated)
                }
            }

            gcTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                self?.shelf.sweepRetired()
                self?.shelf.sweepStagingOrphans()
            }

            shelf.log("event=launch pid=\(getpid()) active=\(NSApp.isActive) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")")
        } catch {
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        shelf?.clear()
        if let (objectsFD, _) = try? openVerifiedDir(path: shelf.paths.objectsDir) {
            let scanFD = dup(objectsFD)
            if scanFD >= 0, let dir = fdopendir(scanFD) {
                while let entry = readdir(dir) {
                    let name = withUnsafePointer(to: &entry.pointee.d_name) {
                        $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX) + 1) { String(cString: $0) }
                    }
                    if name == "." || name == ".." { continue }
                    removeDirTreeSafely(parentFD: objectsFD, name: name)
                }
                closedir(dir)
            }
            close(objectsFD)
        }
    }

    private func setupPanel() {
        panel = NSPanel(
            contentRect: NSRect(x: 80, y: 120, width: 380, height: 260),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "Poros Spool Probe"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: 260))
        headerDragAll = SpoolDragAllView(shelf: shelf, frame: NSRect(x: 12, y: 212, width: 250, height: 36))
        headerDragAll.translatesAutoresizingMaskIntoConstraints = false

        let clearBtn = NSButton(title: "Clear", target: self, action: #selector(clearClicked))
        clearBtn.translatesAutoresizingMaskIntoConstraints = false

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false

        stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.alignment = .leading
        stackView.spacing = 6
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = stackView

        root.addSubview(headerDragAll)
        root.addSubview(clearBtn)
        root.addSubview(scroll)

        NSLayoutConstraint.activate([
            headerDragAll.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            headerDragAll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            headerDragAll.heightAnchor.constraint(equalToConstant: 36),
            headerDragAll.trailingAnchor.constraint(equalTo: clearBtn.leadingAnchor, constant: -8),

            clearBtn.centerYAnchor.constraint(equalTo: headerDragAll.centerYAnchor),
            clearBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            clearBtn.widthAnchor.constraint(equalToConstant: 70),

            scroll.topAnchor.constraint(equalTo: headerDragAll.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
            stackView.widthAnchor.constraint(equalTo: scroll.widthAnchor),
        ])

        panel.contentView = root
    }

    private func wireShelf() {
        shelf.onVisibility = { [weak self] visible in
            guard let self else { return }
            if visible {
                self.panel.orderFrontRegardless()
            } else {
                self.panel.orderOut(nil)
            }
        }
        shelf.onNewItems = { [weak self] in
            guard let self else { return }
            self.panel.orderFrontRegardless()
            self.shelf.log("event=panel_show active=\(NSApp.isActive) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")")
        }
        shelf.$items
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in
                self?.rebuildRows(items)
            }
            .store(in: &cancellables)
    }

    private func rebuildRows(_ items: [ShelfObject]) {
        headerDragAll.needsDisplay = true
        for view in stackView.arrangedSubviews {
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for item in items {
            let row = SpoolDragRowView(item: item, shelf: shelf, frame: NSRect(x: 0, y: 0, width: 350, height: 32)) { [weak shelf] in
                _ = shelf?.removeItem(item.id)
            }
            row.translatesAutoresizingMaskIntoConstraints = false
            row.heightAnchor.constraint(equalToConstant: 32).isActive = true
            stackView.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }
    }

    @objc private func clearClicked() {
        shelf.clear()
    }
}

@main
struct SpoolGUIMain {
    static func main() {
        umask(0o077)
        let app = NSApplication.shared
        let delegate = SpoolAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
