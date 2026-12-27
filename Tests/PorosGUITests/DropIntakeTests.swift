import AppKit
import XCTest
@testable import PorosCore
@testable import PorosGUI

private final class FakeDraggingInfo: NSObject, NSDraggingInfo {
    let draggingDestinationWindow: NSWindow?
    let draggingSourceOperationMask: NSDragOperation
    let draggingLocation: NSPoint
    let draggedImage: NSImage? = nil
    let draggingPasteboard: NSPasteboard
    let draggingSource: Any?
    let draggingSequenceNumber: Int = 1
    var animatesToDestination: Bool = false
    var draggingFormation: NSDraggingFormation = .default
    var numberOfValidItemsForDrop: Int = 0
    var springLoadingHighlight: NSSpringLoadingHighlight = .none

    init(
        window: NSWindow? = nil,
        pasteboard: NSPasteboard,
        operationMask: NSDragOperation = .copy,
        source: Any? = nil,
        location: NSPoint = .zero
    ) {
        self.draggingDestinationWindow = window
        self.draggingPasteboard = pasteboard
        self.draggingSourceOperationMask = operationMask
        self.draggingSource = source
        self.draggingLocation = location
        super.init()
    }

    var draggedImageLocation: NSPoint { draggingLocation }

    func slideDraggedImage(to screenPoint: NSPoint) {}

    override func namesOfPromisedFilesDropped(atDestination dropDestination: URL) -> [String]? { nil }

    func enumerateDraggingItems(
        options enumOpts: NSDraggingItemEnumerationOptions = [],
        for view: NSView?,
        classes classArray: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}

    func resetSpringLoading() {}
}

private final class FakePromiseReceiver: FilePromiseReceiving {
    let fileNames: [String]
    private let handler: (URL, OperationQueue, @escaping (URL, Error?) -> Void) -> Void

    init(
        fileNames: [String],
        handler: @escaping (URL, OperationQueue, @escaping (URL, Error?) -> Void) -> Void
    ) {
        self.fileNames = fileNames
        self.handler = handler
    }

    func receivePromisedFiles(
        atDestination destinationDir: URL,
        options: [AnyHashable: Any],
        operationQueue: OperationQueue,
        reader: @escaping (URL, Error?) -> Void
    ) {
        handler(destinationDir, operationQueue, reader)
    }
}

final class DropIntakeTests: XCTestCase {
    private let root = "/private/tmp/poros-drop-tests-\(UUID().uuidString)"
    private let files = FileManager.default
    private var pasteboards: [NSPasteboard] = []

    override func setUpWithError() throws {
        _ = NSApplication.shared
        try files.createDirectory(atPath: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        for pasteboard in pasteboards {
            pasteboard.releaseGlobally()
        }
        pasteboards.removeAll()
        try files.removeItem(atPath: root)
    }

    private func makePasteboard(_ objects: [NSPasteboardWriting]) -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboards.append(pasteboard)
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects(objects))
        return pasteboard
    }

    private func makeFile(_ name: String, content: String = "payload") throws -> URL {
        let url = URL(fileURLWithPath: root + "/" + name)
        try Data(content.utf8).write(to: url)
        return url
    }

    private func render(_ view: NSView) -> NSBitmapImageRep {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    private func differingPixels(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep) -> Int {
        guard lhs.pixelsWide == rhs.pixelsWide,
              lhs.pixelsHigh == rhs.pixelsHigh,
              lhs.bytesPerRow == rhs.bytesPerRow,
              lhs.bitsPerPixel == rhs.bitsPerPixel,
              let left = lhs.bitmapData,
              let right = rhs.bitmapData else {
            return 0
        }
        let bytesPerPixel = lhs.bitsPerPixel / 8
        var count = 0
        for y in 0..<lhs.pixelsHigh {
            let leftRow = left.advanced(by: y * lhs.bytesPerRow)
            let rightRow = right.advanced(by: y * rhs.bytesPerRow)
            for x in 0..<lhs.pixelsWide {
                let offset = x * bytesPerPixel
                if memcmp(leftRow + offset, rightRow + offset, bytesPerPixel) != 0 {
                    count += 1
                }
            }
        }
        return count
    }

    func testLocalURLDropHardensSnapshotAndPreservesOrder() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let first = try makeFile("first.txt", content: "one")
        let second = try makeFile("second.txt", content: "two")
        let qVal = Array("0081;65000000;Safari;".utf8)
        let cVal = Array("custom".utf8)
        XCTAssertEqual(setxattr(first.path, SpoolPolicy.quarantineXattr, qVal, qVal.count, 0, 0), 0)
        XCTAssertEqual(setxattr(first.path, "com.poros.custom", cVal, cVal.count, 0, 0), 0)

        let intake = DropIntake()
        intake.shelf = shelf
        var alerts: [DropAlertContent] = []
        intake.onError = { alerts.append($0) }

        let done = expectation(description: "local drop staged")
        let pb = makePasteboard([first as NSURL, second as NSURL])
        let info = FakeDraggingInfo(pasteboard: pb)
        XCTAssertTrue(intake.performDrop(info) { result in
            if case .failure(let err) = result { XCTFail("unexpected error: \(err)") }
            done.fulfill()
        })
        wait(for: [done], timeout: 5)

        XCTAssertTrue(alerts.isEmpty)
        XCTAssertEqual(shelf.items.map(\.name), ["first.txt", "second.txt"])
        XCTAssertEqual(try String(contentsOf: shelf.items[0].url), "one")
        XCTAssertEqual(try String(contentsOf: shelf.items[1].url), "two")

        var st = stat()
        XCTAssertEqual(lstat(shelf.items[0].url.path, &st), 0)
        XCTAssertEqual(st.st_mode & 0o777, 0o400)
        XCTAssertEqual(st.st_nlink, 1)
        XCTAssertGreaterThan(getxattr(shelf.items[0].url.path, SpoolPolicy.quarantineXattr, nil, 0, 0, 0), 0)
        XCTAssertEqual(getxattr(shelf.items[0].url.path, "com.poros.custom", nil, 0, 0, 0), -1)
        XCTAssertEqual(try String(contentsOf: first), "one")
    }

    func testPromisedMixedAndMultiFileDropPreserveOrderAndCleanStaging() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let localA = try makeFile("local-a.txt", content: "A")
        let localB = try makeFile("local-b.txt", content: "B")

        let singlePromise = FakePromiseReceiver(fileNames: ["promised.txt"]) { dir, queue, reader in
            queue.addOperation {
                let target = dir.appendingPathComponent("promised.txt")
                try? Data("P".utf8).write(to: target)
                reader(target, nil)
            }
        }
        let multiPromise = FakePromiseReceiver(fileNames: ["m1.txt", "m2.txt"]) { dir, queue, reader in
            queue.addOperation {
                let t1 = dir.appendingPathComponent("m1.txt")
                let t2 = dir.appendingPathComponent("m2.txt")
                try? Data("M1".utf8).write(to: t1)
                try? Data("M2".utf8).write(to: t2)
                reader(t1, nil)
                reader(t2, nil)
            }
        }

        let intake = DropIntake()
        intake.shelf = shelf
        var alerts: [DropAlertContent] = []
        intake.onError = { alerts.append($0) }

        let done = expectation(description: "mixed promise drop staged")
        intake.stagePayload([
            .localURL(localA),
            .promise(singlePromise),
            .promise(multiPromise),
            .localURL(localB),
        ]) { result in
            if case .failure(let err) = result { XCTFail("unexpected error: \(err)") }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)

        XCTAssertTrue(alerts.isEmpty)
        XCTAssertEqual(shelf.items.map(\.name), ["local-a.txt", "promised.txt", "m1.txt", "m2.txt", "local-b.txt"])
        let leftovers = (try? files.contentsOfDirectory(atPath: layout.stagingDir)) ?? []
        XCTAssertTrue(leftovers.isEmpty)
    }

    func testSelfDropAndNonFileURLsRejectedDuringHover() throws {
        let file = try makeFile("file.txt")
        let filePB = makePasteboard([file as NSURL])
        let selfInfo = FakeDraggingInfo(pasteboard: filePB, source: NSObject())
        XCTAssertFalse(DropIntake.canAccept(selfInfo))

        let webPB = makePasteboard([URL(string: "https://example.com")! as NSURL])
        let webInfo = FakeDraggingInfo(pasteboard: webPB)
        XCTAssertFalse(DropIntake.canAccept(webInfo))

        let genericInfo = FakeDraggingInfo(pasteboard: filePB, operationMask: .generic)
        XCTAssertFalse(DropIntake.canAccept(genericInfo))

        let textPB = NSPasteboard.withUniqueName()
        pasteboards.append(textPB)
        textPB.clearContents()
        textPB.setString("plain text", forType: .string)
        let textInfo = FakeDraggingInfo(pasteboard: textPB)
        XCTAssertFalse(DropIntake.canAccept(textInfo))

        let manifest = ManifestRootView(frame: NSRect(x: 0, y: 0, width: ManifestRootView.width, height: 260))
        let mini = MiniRootView(frame: NSRect(x: 0, y: 0, width: 235, height: 49))
        XCTAssertEqual(manifest.draggingEntered(selfInfo), [])
        XCTAssertEqual(manifest.draggingEntered(webInfo), [])
        XCTAssertEqual(mini.draggingEntered(selfInfo), [])
        XCTAssertEqual(mini.draggingEntered(webInfo), [])
    }

    func testInvalidDropsAndPromisesFailClosedWithoutMutation() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let policy = SpoolPolicy(maxTotalBytes: 1024, promiseTimeout: 0.15)
        let shelf = Shelf(layout: layout, policy: policy)
        let intake = DropIntake()
        intake.shelf = shelf
        var alerts: [DropAlertContent] = []
        intake.onError = { alerts.append($0) }

        // Directory drop rejected.
        let dirURL = URL(fileURLWithPath: root + "/folder")
        try files.createDirectory(at: dirURL, withIntermediateDirectories: false)
        let dirDone = expectation(description: "dir rejected")
        intake.stagePayload([.localURL(dirURL)]) { result in
            if case .success = result { XCTFail("expected directory rejection") }
            dirDone.fulfill()
        }
        wait(for: [dirDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 1)

        // >20 unique files rejected.
        let twentyOne = try (0..<21).map { try makeFile("many-\($0).txt") }
        let manyDone = expectation(description: "21 rejected")
        intake.stagePayload(twentyOne.map { .localURL($0) }) { result in
            if case .success = result { XCTFail("expected >20 rejection") }
            manyDone.fulfill()
        }
        wait(for: [manyDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 2)

        // Quota exceeded rejected.
        let tooBig = URL(fileURLWithPath: root + "/big.bin")
        try Data(repeating: 0x41, count: 1500).write(to: tooBig)
        let quotaDone = expectation(description: "quota rejected")
        intake.stagePayload([.localURL(tooBig)]) { result in
            if case .success = result { XCTFail("expected quota rejection") }
            quotaDone.fulfill()
        }
        wait(for: [quotaDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 3)

        // Promised symlink rejected.
        let outside = try makeFile("outside.txt", content: "secret")
        let symPromise = FakePromiseReceiver(fileNames: ["sym.txt"]) { dir, queue, reader in
            queue.addOperation {
                let target = dir.appendingPathComponent("sym.txt")
                try? FileManager.default.createSymbolicLink(at: target, withDestinationURL: outside)
                reader(target, nil)
            }
        }
        let symDone = expectation(description: "symlink promise rejected")
        intake.stagePayload([.promise(symPromise)]) { result in
            if case .success = result { XCTFail("expected symlink promise rejection") }
            symDone.fulfill()
        }
        wait(for: [symDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 4)

        // Promised path outside incoming rejected.
        let escapedPromise = FakePromiseReceiver(fileNames: ["outside.txt"]) { _, queue, reader in
            queue.addOperation { reader(outside, nil) }
        }
        let escDone = expectation(description: "escaped promise rejected")
        intake.stagePayload([.promise(escapedPromise)]) { result in
            if case .success = result { XCTFail("expected escaped promise rejection") }
            escDone.fulfill()
        }
        wait(for: [escDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 5)

        // Promised directory rejected.
        let dirPromise = FakePromiseReceiver(fileNames: ["subdir"]) { dir, queue, reader in
            queue.addOperation {
                let target = dir.appendingPathComponent("subdir")
                try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
                reader(target, nil)
            }
        }
        let dirPromiseDone = expectation(description: "dir promise rejected")
        intake.stagePayload([.promise(dirPromise)]) { result in
            if case .success = result { XCTFail("expected dir promise rejection") }
            dirPromiseDone.fulfill()
        }
        wait(for: [dirPromiseDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 6)

        // Promise provider error alerts and cleans up.
        let errPromise = FakePromiseReceiver(fileNames: ["fail.txt"]) { dir, queue, reader in
            queue.addOperation {
                let err = NSError(domain: "TestError", code: 42, userInfo: [NSLocalizedDescriptionKey: "boom"])
                reader(dir.appendingPathComponent("fail.txt"), err)
            }
        }
        let errDone = expectation(description: "error promise rejected")
        intake.stagePayload([.promise(errPromise)]) { result in
            if case .success = result { XCTFail("expected error promise rejection") }
            errDone.fulfill()
        }
        wait(for: [errDone], timeout: 5)
        XCTAssertEqual(alerts.count, 7)

        // Promise timeout alerts and cleans up.
        let stallPromise = FakePromiseReceiver(fileNames: ["slow.txt"]) { _, _, _ in }
        let timeoutDone = expectation(description: "timeout promise rejected")
        intake.stagePayload([.promise(stallPromise)]) { result in
            if case .success = result { XCTFail("expected timeout rejection") }
            timeoutDone.fulfill()
        }
        wait(for: [timeoutDone], timeout: 5)
        XCTAssertEqual(alerts.count, 8)

        // User cancellation stays silent and cleans up.
        let cancelPromise = FakePromiseReceiver(fileNames: ["cancel.txt"]) { dir, queue, reader in
            queue.addOperation {
                let cancel = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
                reader(dir.appendingPathComponent("cancel.txt"), cancel)
            }
        }
        let cancelDone = expectation(description: "cancel silent")
        intake.stagePayload([.promise(cancelPromise)]) { result in
            if case .success = result { XCTFail("expected cancelled failure") }
            cancelDone.fulfill()
        }
        wait(for: [cancelDone], timeout: 5)
        XCTAssertEqual(alerts.count, 8)

        let leftovers = (try? files.contentsOfDirectory(atPath: layout.stagingDir)) ?? []
        XCTAssertTrue(leftovers.isEmpty)
    }

    func testDropHoverRenderingLightAndDarkOnBothPanels() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let file = try makeFile("hover.txt", content: "hover")
        let pb = makePasteboard([file as NSURL])
        let info = FakeDraggingInfo(pasteboard: pb)

        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = NSAppearance(named: appearanceName)

            let manifest = ManifestRootView(frame: NSRect(x: 0, y: 0, width: ManifestRootView.width, height: 260))
            manifest.configure(shelf: shelf, onCollapse: {})
            let manifestWin = NSWindow(
                contentRect: manifest.bounds,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            manifestWin.isReleasedWhenClosed = false
            manifestWin.appearance = appearance
            manifestWin.contentView = manifest
            defer { manifestWin.orderOut(nil) }

            let mBase = render(manifest)
            XCTAssertEqual(manifest.draggingEntered(info), .copy)
            let mHover = render(manifest)
            XCTAssertGreaterThan(differingPixels(mBase, mHover), 0)
            manifest.draggingExited(info)
            let mRestored = render(manifest)
            XCTAssertEqual(differingPixels(mBase, mRestored), 0)

            let mini = MiniRootView(frame: NSRect(x: 0, y: 0, width: 235, height: 49))
            mini.configure(shelf: shelf)
            mini.configure(items: [], isInactive: false)
            let miniWin = NSWindow(
                contentRect: mini.bounds,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            miniWin.isReleasedWhenClosed = false
            miniWin.appearance = appearance
            miniWin.contentView = mini
            defer { miniWin.orderOut(nil) }

            let miniBase = render(mini)
            XCTAssertEqual(mini.draggingEntered(info), .copy)
            let miniHover = render(mini)
            XCTAssertGreaterThan(differingPixels(miniBase, miniHover), 0)
            mini.draggingExited(info)
            let miniRestored = render(mini)
            XCTAssertEqual(differingPixels(miniBase, miniRestored), 0)
        }
    }

    func testMiniWindowGripMovesPanelSeparatelyFromFileDrag() throws {
        let mini = MiniRootView(frame: NSRect(x: 0, y: 0, width: 235, height: 49))
        let panel = MiniPanel(contentView: mini)
        let gripPoint = NSPoint(x: 180, y: 24)
        let grip = try XCTUnwrap(mini.hitTest(gripPoint) as? MiniMoveHandle)
        XCTAssertTrue(mini.hitTest(NSPoint(x: 60, y: 24)) is MiniDragView)
        XCTAssertTrue(mini.hitTest(NSPoint(x: 214, y: 24)) is MiniExpandButton)

        func event(_ type: NSEvent.EventType, at location: NSPoint) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                clickCount: 1, pressure: 1
            ))
        }

        let origin = panel.frame.origin
        grip.mouseDown(with: try event(.leftMouseDown, at: gripPoint))
        grip.mouseDragged(with: try event(.leftMouseDragged, at: NSPoint(x: 207, y: 36)))
        grip.mouseUp(with: try event(.leftMouseUp, at: gripPoint))
        XCTAssertEqual(panel.frame.origin, NSPoint(x: origin.x + 27, y: origin.y + 12))
        XCTAssertEqual(panel.movedOrigin, panel.frame.origin)
        XCTAssertFalse(panel.isMoving)
    }

    func testMiniWindowMenuHidesOnlyMiniPanel() {
        let delegate = AppDelegate()
        delegate.miniPanel = MiniPanel(contentView: NSView())
        delegate.fullPanel = FloatingPanel(contentView: NSView())
        let item = NSMenuItem(title: "", action: #selector(AppDelegate.toggleMiniPanel), keyEquivalent: "")
        defer {
            delegate.miniPanel.orderOut(nil)
            delegate.fullPanel.orderOut(nil)
        }

        XCTAssertTrue(delegate.validateMenuItem(item))
        XCTAssertEqual(item.title, "Show mini window")
        delegate.miniPanel.orderFrontRegardless()
        delegate.displayState = .mini
        XCTAssertTrue(delegate.validateMenuItem(item))
        XCTAssertEqual(item.title, "Hide mini window")
        delegate.toggleMiniPanel()
        XCTAssertFalse(delegate.miniPanel.isVisible)
        XCTAssertEqual(delegate.displayState, .hidden)

        delegate.fullPanel.orderFrontRegardless()
        delegate.miniPanel.orderFrontRegardless()
        delegate.displayState = .full
        delegate.toggleMiniPanel()
        XCTAssertFalse(delegate.miniPanel.isVisible)
        XCTAssertTrue(delegate.fullPanel.isVisible)
        XCTAssertEqual(delegate.displayState, .full)
        XCTAssertTrue(delegate.validateMenuItem(item))
        XCTAssertEqual(item.title, "Show mini window")
    }

    func testEmptyMiniWindowStagesDroppedFile() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let mini = MiniRootView(frame: NSRect(x: 0, y: 0, width: 235, height: 49))
        mini.configure(shelf: shelf)
        mini.configure(items: [], isInactive: false)

        let window = NSWindow(
            contentRect: mini.bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = mini
        defer { window.orderOut(nil) }

        let emptyImg = render(mini)
        let file = try makeFile("dropped.txt", content: "from-mini")
        let pb = makePasteboard([file as NSURL])
        let info = FakeDraggingInfo(pasteboard: pb)

        let done = expectation(description: "mini drop staged")
        XCTAssertTrue(mini.dropIntake.performDrop(info) { result in
            if case .failure(let err) = result { XCTFail("unexpected error: \(err)") }
            done.fulfill()
        })
        wait(for: [done], timeout: 5)

        XCTAssertEqual(shelf.items.map(\.name), ["dropped.txt"])
        mini.configure(items: shelf.items, isInactive: false)
        let filledImg = render(mini)
        XCTAssertGreaterThan(differingPixels(emptyImg, filledImg), 0)
    }

    func testPromiseReceiverRegisteredSynchronouslyAndDetachedPerformDropReturnsFalse() throws {
        let file = try makeFile("detached.txt")
        let detachedIntake = DropIntake()
        let pb = makePasteboard([file as NSURL])
        XCTAssertFalse(detachedIntake.performDrop(FakeDraggingInfo(pasteboard: pb)))

        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let intake = DropIntake()
        intake.shelf = shelf
        var registeredSynchronously = false
        let promise = FakePromiseReceiver(fileNames: ["sync.txt"]) { dir, queue, reader in
            registeredSynchronously = true
            queue.addOperation {
                let target = dir.appendingPathComponent("sync.txt")
                try? Data("sync".utf8).write(to: target)
                reader(target, nil)
            }
        }

        let done = expectation(description: "sync promise staged")
        intake.stagePayload([.promise(promise)]) { result in
            if case .failure(let err) = result { XCTFail("unexpected error: \(err)") }
            done.fulfill()
        }
        XCTAssertTrue(registeredSynchronously)
        wait(for: [done], timeout: 5)
        XCTAssertEqual(shelf.items.map(\.name), ["sync.txt"])
    }

    func testRemoteHostFileURLRejectedAndTimeoutNotBlockedByWorkQueue() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let policy = SpoolPolicy(promiseTimeout: 0.15)
        let shelf = Shelf(layout: layout, policy: policy)
        let intake = DropIntake()
        intake.shelf = shelf
        var alerts: [DropAlertContent] = []
        intake.onError = { alerts.append($0) }

        let localFile = try makeFile("local.txt", content: "ok")
        let remoteURL = try XCTUnwrap(URL(string: "file://otherhost" + localFile.path))
        let remoteDone = expectation(description: "remote host rejected")
        intake.stagePayload([.localURL(remoteURL)]) { result in
            if case .success = result { XCTFail("expected remote host rejection") }
            remoteDone.fulfill()
        }
        wait(for: [remoteDone], timeout: 5)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 1)

        // A bad local URL in a mixed drop rejects without invoking the promises.
        var promiseInvoked = false
        let mixedStall = FakePromiseReceiver(fileNames: ["mixed.txt"]) { _, _, _ in
            promiseInvoked = true
        }
        let mixedDone = expectation(description: "mixed remote rejected promptly")
        intake.stagePayload([.localURL(remoteURL), .promise(mixedStall)]) { result in
            if case .success = result { XCTFail("expected mixed remote rejection") }
            mixedDone.fulfill()
        }
        wait(for: [mixedDone], timeout: 5)
        XCTAssertFalse(promiseInvoked)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(alerts.count, 2)

        let stall = FakePromiseReceiver(fileNames: ["stall.txt"]) { _, _, _ in }
        // Occupy the work queue: the timeout must fire off it, not wait behind this block.
        let queueBlocked = expectation(description: "work queue blocked")
        let releaseQueue = DispatchSemaphore(value: 0)
        intake.workQueue.async {
            queueBlocked.fulfill()
            releaseQueue.wait()
        }
        wait(for: [queueBlocked], timeout: 5)
        let start = Date()
        let timeoutDone = expectation(description: "timeout fires promptly")
        intake.stagePayload([.promise(stall)]) { result in
            if case .success = result { XCTFail("expected timeout") }
            timeoutDone.fulfill()
        }
        wait(for: [timeoutDone], timeout: 2)
        releaseQueue.signal()
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.0)
        XCTAssertEqual(alerts.count, 3)
    }

    func testRealAlertDoesNotBlockMainQueue() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        let intake = DropIntake()
        intake.shelf = shelf
        // Keep the default onError (presentAlert): the real modal alert must open.

        let localFile = try makeFile("alert-local.txt", content: "ok")
        let remoteURL = try XCTUnwrap(URL(string: "file://otherhost" + localFile.path))

        // Watchdog from a background queue so a regression (alert inside a
        // main-queue block) fails cleanly instead of hanging the test: it
        // records that it had to abort the modal before the probe could run.
        var watchdogFired = false
        let watchdog = DispatchWorkItem {
            watchdogFired = true
            NSApp.abortModal()
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: watchdog)

        var mainQueueRan = false
        let probeDone = expectation(description: "main queue runs while alert is open")
        intake.stagePayload([.localURL(remoteURL)]) { result in
            if case .success = result { XCTFail("expected remote host rejection") }
        }
        DispatchQueue.main.async {
            mainQueueRan = NSApp.modalWindow != nil
            probeDone.fulfill()
            NSApp.abortModal()
        }
        wait(for: [probeDone], timeout: 5)
        watchdog.cancel()
        XCTAssertTrue(mainQueueRan)
        XCTAssertFalse(watchdogFired)
        XCTAssertTrue(shelf.items.isEmpty)
    }
}
