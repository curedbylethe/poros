import AppKit
import Combine
import PorosCore
import QuartzCore

final class FloatingPanel: NSPanel {
    var onClose: (() -> Void)?
    var onSelectAll: (() -> Void)?

    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 260),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = "Poros"
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = false
        self.contentView = contentView
    }

    override var canBecomeKey: Bool { true }

    override func close() {
        onClose?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased() {
            switch key {
            case "q":
                NSApp.terminate(nil)
                return true
            case "a":
                onSelectAll?()
                return true
            case "w":
                close()
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class MiniPanel: NSPanel {
    var onClose: (() -> Void)?
    private(set) var movedOrigin: NSPoint?
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?

    var isMoving: Bool { dragStart != nil }

    func beginMove(with event: NSEvent) {
        dragStart = (convertPoint(toScreen: event.locationInWindow), frame.origin)
    }

    func move(with event: NSEvent) {
        guard let dragStart else { return }
        let mouse = convertPoint(toScreen: event.locationInWindow)
        let origin = NSPoint(
            x: dragStart.origin.x + mouse.x - dragStart.mouse.x,
            y: dragStart.origin.y + mouse.y - dragStart.mouse.y
        )
        guard origin != frame.origin else { return }
        setFrameOrigin(origin)
        movedOrigin = frame.origin
    }

    func endMove() {
        dragStart = nil
    }

    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 235, height: 49),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = "Poros"
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = false
        self.contentView = contentView
    }

    override var canBecomeKey: Bool { true }

    override func close() {
        onClose?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased() {
            switch key {
            case "q":
                NSApp.terminate(nil)
                return true
            case "w":
                close()
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    enum DisplayState {
        case hidden
        case mini
        case full
    }

    var fullPanel: FloatingPanel!
    var miniPanel: MiniPanel!
    var statusItem: NSStatusItem!
    var shelf: Shelf!
    private var listener: Listener?
    private var gcTimer: Timer?
    var displayState: DisplayState = .hidden
    private var miniAnimationID = 0
    private var cancellables = Set<AnyCancellable>()
    private var manifestRoot: ManifestRootView!
    private var miniRoot: MiniRootView!
    private var miniIsInactive = false
    private var lastItemCount = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        let endpoint: Endpoint
        do {
            endpoint = try Endpoint()
        } catch {
            NSApp.terminate(nil)
            return
        }
        shelf = Shelf(layout: endpoint.layout)

        manifestRoot = ManifestRootView(frame: NSRect(x: 0, y: 0, width: 320, height: 261))
        manifestRoot.autoresizingMask = [.width, .height]
        manifestRoot.configure(shelf: shelf) { [weak self] in
            self?.handlePanelClose()
        }
        fullPanel = FloatingPanel(contentView: manifestRoot)
        fullPanel.isReleasedWhenClosed = false
        fullPanel.onClose = { [weak self] in
            self?.handlePanelClose()
        }
        fullPanel.onSelectAll = { [weak self] in
            self?.selectAllInFullPanel()
        }

        miniRoot = MiniRootView(frame: NSRect(x: 0, y: 0, width: 235, height: 49))
        miniRoot.configure(shelf: shelf)
        miniRoot.autoresizingMask = [.width, .height]
        miniRoot.onExpand = { [weak self] in
            self?.showFull()
        }
        miniRoot.onDropHighlightChange = { [weak self] highlighted in
            guard let self, self.miniIsInactive else { return }
            self.miniPanel.alphaValue = highlighted ? 1.0 : 0.5
        }
        miniPanel = MiniPanel(contentView: miniRoot)
        miniPanel.onClose = { [weak self] in
            self?.handlePanelClose()
        }
        let behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]
        fullPanel.collectionBehavior = behavior
        miniPanel.collectionBehavior = behavior
        miniPanel.isReleasedWhenClosed = false

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let template = Bundle.main.image(forResource: "ObliqueCutTemplate") {
            template.isTemplate = true
            statusItem.button?.image = template
            statusItem.button?.imagePosition = .imageOnly
        } else {
            statusItem.button?.image = NSImage(
                systemSymbolName: "tray.full.fill",
                accessibilityDescription: "Poros"
            )
        }
        statusItem.button?.toolTip = "Poros"
        statusItem.button?.setAccessibilityLabel("Poros")
        let menu = NSMenu()
        let miniMenuItem = NSMenuItem(
            title: "Show mini window", action: #selector(toggleMiniPanel), keyEquivalent: ""
        )
        miniMenuItem.target = self
        menu.addItem(miniMenuItem)
        menu.addItem(NSMenuItem(
            title: "Open manifest", action: #selector(openFullPanel), keyEquivalent: ""
        ))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(
            title: "Quit Poros", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
        ))
        statusItem.menu = menu

        shelf.onVisibility = { [weak self] visible in
            guard let self else { return }
            if visible {
                self.showFull(makeKey: false)
            } else {
                self.displayState = .hidden
                self.fullPanel.orderOut(nil)
                self.orderOutMini(resetInteraction: true)
            }
        }
        shelf.onNewItems = { [weak self] in
            guard let self else { return }
            switch self.displayState {
            case .hidden: self.showMini()
            case .full where !self.miniPanel.isVisible: self.showInactiveMini()
            default: break
            }
        }
        shelf.$items
            .sink { [weak self] items in
                guard let self else { return }
                let becameEmpty = items.isEmpty && self.lastItemCount > 0
                self.lastItemCount = items.count
                self.miniRoot?.configure(items: items, isInactive: self.miniIsInactive)
                self.manifestRoot?.update(items: items)
                if self.displayState == .full {
                    self.resizeManifestKeepingTop()
                }
                if items.isEmpty {
                    switch self.displayState {
                    case .mini where becameEmpty:
                        self.hideMini()
                    case .full:
                        self.orderOutMini(resetInteraction: true)
                    default:
                        break
                    }
                }
            }
            .store(in: &cancellables)
        do {
            listener = try Listener(
                endpoint: endpoint,
                onAcquiredLock: { [shelf] in
                    shelf?.startupRecovery()
                },
                openFiles: { [shelf] selection in
                    try DispatchQueue.main.sync { try shelf!.openForPut(selection) }
                }
            ) { [layout = endpoint.layout, shelf] request in
                let change = try Change(request, layout: layout)
                return try DispatchQueue.main.sync { try shelf!.commit(change) }
            }
        } catch {
            NSApp.terminate(nil)
            return
        }

        gcTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.shelf.sweepRetired()
            self?.shelf.sweepStagingOrphans()
        }

    }

    func applicationWillTerminate(_ notification: Notification) {
        gcTimer?.invalidate()
        gcTimer = nil
        listener = nil
        shelf?.shutdownCleanup()
    }

    func configureMiniView(isInactive: Bool) {
        miniIsInactive = isInactive
        let size = NSSize(width: 235, height: 49)
        miniRoot.configure(items: shelf.items, isInactive: isInactive)
        miniRoot.frame = NSRect(origin: .zero, size: size)
        miniPanel.contentView = miniRoot
        miniPanel.setContentSize(size)
    }

    func showMini(allowEmpty: Bool = false) {
        guard !shelf.items.isEmpty || allowEmpty else {
            hideMini()
            return
        }
        displayState = .mini
        configureMiniView(isInactive: false)
        fullPanel.orderOut(nil)
        miniPanel.ignoresMouseEvents = false
        miniAnimationID += 1
        let animationID = miniAnimationID
        let finalOrigin = miniOrigin()
        if miniPanel.movedOrigin != nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            miniPanel.alphaValue = 1
            miniPanel.setFrameOrigin(finalOrigin)
            miniPanel.orderFrontRegardless()
            return
        }
        let startOrigin = NSPoint(
            x: finalOrigin.x - miniPanel.frame.size.width - 18,
            y: finalOrigin.y
        )
        miniPanel.alphaValue = 0.85
        miniPanel.setFrame(NSRect(origin: startOrigin, size: miniPanel.frame.size), display: true)
        miniPanel.orderFrontRegardless()
        miniPanel.display()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 1.0
            context.allowsImplicitAnimation = true
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.12, 0.9, 0.2, 1)
            miniPanel.animator().setFrame(NSRect(origin: finalOrigin, size: miniPanel.frame.size), display: true)
            miniPanel.animator().alphaValue = 1
        } completionHandler: { [weak self] in
            guard let self, self.miniAnimationID == animationID else { return }
            self.miniPanel.alphaValue = 1
            self.miniPanel.ignoresMouseEvents = false
        }
    }

    private func visibleFrameForManifest() -> NSRect {
        let screen = fullPanel.screen ?? NSScreen.main ?? NSScreen.screens.first
        return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
    }

    private func manifestSize() -> NSSize {
        let height = manifestRoot.desiredHeight(forVisibleFrame: visibleFrameForManifest())
        return NSSize(width: ManifestRootView.width, height: height)
    }

    private func resizeManifestKeepingTop() {
        guard let manifestRoot else { return }
        let oldFrame = fullPanel.frame
        let size = manifestSize()
        manifestRoot.frame = NSRect(origin: .zero, size: size)
        fullPanel.setContentSize(size)
        var origin = NSPoint(x: oldFrame.minX, y: oldFrame.maxY - size.height)
        let visible = visibleFrameForManifest()
        origin.x = max(visible.minX, min(origin.x, visible.maxX - size.width))
        origin.y = max(visible.minY, min(origin.y, visible.maxY - size.height))
        fullPanel.setFrame(NSRect(origin: origin, size: size), display: true)
        manifestRoot.layoutSubtreeIfNeeded()
    }

    func showFull(makeKey: Bool = true) {
        displayState = .full
        if shelf.items.isEmpty {
            orderOutMini(resetInteraction: true)
        } else {
            showInactiveMini()
        }
        let size = manifestSize()
        manifestRoot.frame = NSRect(origin: .zero, size: size)
        fullPanel.contentView = manifestRoot
        fullPanel.setContentSize(size)
        manifestRoot.frame = NSRect(origin: .zero, size: size)
        manifestRoot.layoutSubtreeIfNeeded()
        fullPanel.orderFrontRegardless()
        positionPanelAtCenter(fullPanel)
        if makeKey { fullPanel.makeKey() }
    }

    func showInactiveMini() {
        configureMiniView(isInactive: true)
        miniAnimationID += 1
        let animationID = miniAnimationID
        if !miniPanel.isVisible {
            miniPanel.setFrameOrigin(miniOrigin())
        }
        miniPanel.ignoresMouseEvents = false
        miniPanel.orderFrontRegardless()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            miniPanel.alphaValue = 0.5
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true
            miniPanel.animator().alphaValue = 0.5
        } completionHandler: { [weak self] in
            guard let self, self.miniAnimationID == animationID else { return }
            self.miniPanel.alphaValue = 0.5
        }
    }

    func restoreMiniFromFull(allowEmpty: Bool = false) {
        fullPanel.orderOut(nil)
        guard !shelf.items.isEmpty || allowEmpty else {
            hideMini()
            return
        }
        displayState = .mini
        configureMiniView(isInactive: false)
        miniPanel.ignoresMouseEvents = false
        miniAnimationID += 1
        let animationID = miniAnimationID
        if !miniPanel.isVisible {
            miniPanel.setFrameOrigin(miniOrigin())
        }
        miniPanel.orderFrontRegardless()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            miniPanel.alphaValue = 1
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.allowsImplicitAnimation = true
            miniPanel.animator().alphaValue = 1
        } completionHandler: { [weak self] in
            guard let self, self.miniAnimationID == animationID else { return }
            self.miniPanel.alphaValue = 1
        }
    }

    func orderOutMini(resetInteraction: Bool) {
        miniAnimationID += 1
        miniPanel.endMove()
        miniPanel.orderOut(nil)
        miniPanel.alphaValue = 1
        if resetInteraction {
            miniPanel.ignoresMouseEvents = false
        }
    }

    func hideMini() {
        displayState = .hidden
        miniAnimationID += 1
        let animationID = miniAnimationID
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            orderOutMini(resetInteraction: true)
            return
        }
        miniPanel.ignoresMouseEvents = false
        let endOrigin = NSPoint(
            x: miniPanel.frame.origin.x - miniPanel.frame.size.width - 18,
            y: miniPanel.frame.origin.y
        )
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 1.5
            context.allowsImplicitAnimation = true
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.12, 0.9, 0.2, 1)
            miniPanel.animator().setFrame(NSRect(origin: endOrigin, size: miniPanel.frame.size), display: true)
            miniPanel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, self.miniAnimationID == animationID else { return }
            self.orderOutMini(resetInteraction: true)
        }
    }

    func handlePanelClose() {
        switch displayState {
        case .hidden:
            fullPanel.orderOut(nil)
            orderOutMini(resetInteraction: true)
        case .mini:
            hideMini()
        case .full:
            if shelf.items.isEmpty {
                displayState = .hidden
                fullPanel.orderOut(nil)
            } else {
                restoreMiniFromFull()
            }
        }
    }

    private func miniOrigin() -> NSPoint {
        if let origin = miniPanel.movedOrigin {
            let frame = NSRect(origin: origin, size: miniPanel.frame.size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) {
                return origin
            }
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return .zero
        }
        let visibleFrame = screen.visibleFrame
        let margin: CGFloat = 18
        return NSPoint(
            x: visibleFrame.minX + margin,
            y: visibleFrame.minY + margin
        )
    }

    func positionPanelAtCenter(_ panel: NSPanel) {
        guard let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first else {
            panel.center()
            return
        }
        let visibleFrame = screen.visibleFrame
        let size = panel.frame.size
        let origin = NSPoint(
            x: visibleFrame.midX - size.width / 2,
            y: visibleFrame.midY - size.height / 2
        )
        panel.setFrameOrigin(origin)
    }

    @objc func openFullPanel() {
        showFull()
    }

    private var isMiniShown: Bool {
        displayState != .hidden && miniPanel.isVisible
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleMiniPanel) {
            item.title = isMiniShown ? "Hide mini window" : "Show mini window"
        }
        return true
    }

    @objc func toggleMiniPanel() {
        if isMiniShown {
            if displayState == .mini {
                displayState = .hidden
            }
            orderOutMini(resetInteraction: true)
        } else if displayState == .full {
            restoreMiniFromFull(allowEmpty: true)
        } else {
            showMini(allowEmpty: true)
        }
    }

    func selectAllInFullPanel() {
        guard displayState == .full,
              let tableView = findTableView(in: fullPanel.contentView) else {
            return
        }
        fullPanel.makeFirstResponder(tableView)
        tableView.selectAll(nil)
    }

    func findTableView(in view: NSView?) -> NSTableView? {
        guard let view else { return nil }
        if let tableView = view as? NSTableView {
            return tableView
        }
        for subview in view.subviews {
            if let tableView = findTableView(in: subview) {
                return tableView
            }
        }
        return nil
    }
}

// Restrict the socket from the instant bind creates it.
umask(0o077)
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)

// Route signals through AppKit so the delegate runs normal shutdown cleanup.
let terminationSignals = [SIGTERM, SIGINT].map { number in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler { app.terminate(nil) }
    source.activate()
    return source
}
// Homebrew can unlink the executable while the app is still running.
let executableWatch = Bundle.main.executableURL.flatMap { url -> DispatchSourceFileSystemObject? in
    let fd = open(url.path, O_EVTONLY | O_CLOEXEC)
    guard fd >= 0 else { return nil }
    let source = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: fd,
        eventMask: [.delete, .rename, .revoke],
        queue: .main
    )
    source.setEventHandler { app.terminate(nil) }
    source.setCancelHandler { close(fd) }
    source.activate()
    return source
}
withExtendedLifetime((terminationSignals, executableWatch)) { app.run() }
