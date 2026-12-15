import PorosCore
import AppKit

private func dragDistance(from start: NSEvent, to current: NSEvent) -> CGFloat {
    let dx = current.locationInWindow.x - start.locationInWindow.x
    let dy = current.locationInWindow.y - start.locationInWindow.y
    return sqrt(dx * dx + dy * dy)
}

func makeStagedDraggingItems(
    items: [ClipItem],
    event: NSEvent,
    view: NSView
) -> [NSDraggingItem] {
    let screenPoint: NSPoint
    if let window = view.window {
        screenPoint = window.convertToScreen(
            NSRect(origin: event.locationInWindow, size: .zero)
        ).origin
    } else {
        screenPoint = event.locationInWindow
    }
    let previewSize = DragPreview.size
    let preview = DragPreview.make(items: items, theme: PorosTheme(view: view))
    let clear = NSImage(size: NSSize(width: 1, height: 1))
    return items.enumerated().map { index, item in
        let draggingItem = NSDraggingItem(pasteboardWriter: item.url as NSURL)
        if index == 0 {
            draggingItem.setDraggingFrame(
                NSRect(
                    x: screenPoint.x + 10,
                    y: screenPoint.y - previewSize.height - 10,
                    width: previewSize.width,
                    height: previewSize.height
                ),
                contents: preview
            )
        } else {
            draggingItem.setDraggingFrame(
                NSRect(x: screenPoint.x, y: screenPoint.y, width: 1, height: 1),
                contents: clear
            )
        }
        return draggingItem
    }
}

class HoverControl: NSControl {
    var onClick: (() -> Void)?
    private(set) var isHovered = false
    private(set) var isPressed = false
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        isPressed = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard isPressed else { return }
        isPressed = false
        needsDisplay = true
        guard isEnabled else { return }
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick?()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 || event.keyCode == 36 || event.keyCode == 76 {
            if isEnabled { onClick?() }
        } else {
            super.keyDown(with: event)
        }
    }

    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    var showsFocusRing: Bool {
        window?.firstResponder === self
    }

    func drawFocusOutline(in rect: CGRect, color: NSColor) {
        guard showsFocusRing else { return }
        let path = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        color.setStroke()
        path.stroke()
    }
}

final class IconButton: HoverControl {
    let icon: PorosIcon
    var onAccent = false
    var hoverBackground = false
    var iconSize: CGFloat = 14

    init(icon: PorosIcon) {
        self.icon = icon
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = true
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) {
        icon = .minus
        super.init(coder: coder)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        if hoverBackground && isHovered && isEnabled {
            theme.inactive.setFill()
            bounds.fill()
        }
        let color = onAccent ? theme.onAccent : theme.foreground
        let iconRect = NSRect(
            x: bounds.midX - iconSize / 2,
            y: bounds.midY - iconSize / 2,
            width: iconSize,
            height: iconSize
        )
        drawPorosIcon(icon, in: iconRect, color: color)
        drawFocusOutline(in: bounds, color: onAccent ? theme.onAccent : theme.foreground)
    }
}

final class ClearButton: HoverControl {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        let font = NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
        let text = "CLEAR"
        let size = PorosText.size(text, font: font)
        let color = theme.clear.withAlphaComponent(isEnabled ? 1 : 0.45)
        let x = bounds.midX - size.width / 2
        let y = bounds.midY - size.height / 2
        PorosText.draw(text, at: CGPoint(x: x, y: y), font: font, color: color)
        if theme.isDark && isEnabled {
            theme.accent.setFill()
            NSRect(x: x, y: y + size.height + 1, width: size.width, height: 1).fill()
        }
        drawFocusOutline(in: bounds, color: theme.foreground)
    }
}

final class DragButton: NSView, NSDraggingSource {
    weak var shelf: Shelf?
    var onSelectAll: (() -> Void)?
    var items: [ClipItem] = []
    var dragEnabled = false {
        didSet {
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
            setAccessibilityEnabled(dragEnabled)
        }
    }

    private var snapshot: [ClipItem] = []
    private var activeDragIDs: [UUID] = []
    private var mouseDownEvent: NSEvent?
    private var isDragging = false
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityRole(.button)
        setAccessibilityLabel("DRAG TO TRANSFER")
        setAccessibilityHelp("Drag selected staged files to another app")
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: dragEnabled && !isDragging ? .openHand : .arrow)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        if !dragEnabled { context.setAlpha(0.5) }
        theme.drag.setFill()
        bounds.fill()
        let iconRect = NSRect(x: 10, y: bounds.midY - 8.5, width: 17, height: 17)
        drawPorosIcon(.grip, in: iconRect, color: theme.dragText)
        let font = NSFont.systemFont(ofSize: 11, weight: .bold)
        let label = "DRAG TO TRANSFER"
        let textSize = PorosText.size(label, font: font, kern: 0.275)
        PorosText.draw(
            label,
            at: CGPoint(x: iconRect.maxX + 9, y: bounds.midY - textSize.height / 2),
            font: font,
            color: theme.dragText,
            kern: 0.275
        )
        let arrowRect = NSRect(x: bounds.width - 10 - 17, y: bounds.midY - 8.5, width: 17, height: 17)
        drawPorosIcon(.arrow, in: arrowRect, color: theme.dragText)
        context.restoreGState()
        if window?.firstResponder === self {
            let path = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
            path.lineWidth = 2
            theme.foreground.setStroke()
            path.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard dragEnabled, !items.isEmpty else { return }
        window?.makeFirstResponder(self)
        snapshot = items
        mouseDownEvent = event
        isDragging = false
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragEnabled,
              !isDragging,
              let mouseDownEvent,
              let shelf,
              dragDistance(from: mouseDownEvent, to: event) >= 4,
              !snapshot.isEmpty,
              snapshot == items else { return }
        guard validateDragOffer(snapshot, shelf: shelf) else {
            self.mouseDownEvent = nil
            isDragging = true
            return
        }
        isDragging = true
        activeDragIDs = snapshot.map(\.id)
        shelf.beginDrag(ids: activeDragIDs)
        window?.invalidateCursorRects(for: self)
        beginDraggingSession(
            with: makeStagedDraggingItems(items: snapshot, event: event, view: self),
            event: event,
            source: self
        )
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
        isDragging = false
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "a" {
            onSelectAll?()
        } else {
            super.keyDown(with: event)
        }
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        shelf?.endDrag(ids: activeDragIDs)
        activeDragIDs = []
        mouseDownEvent = nil
        isDragging = false
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }
}

final class MiniDragView: NSView, NSDraggingSource {
    weak var shelf: Shelf?
    var items: [ClipItem] = []
    var isInactive = false
    var onExpand: (() -> Void)?

    private var snapshot: [ClipItem] = []
    private var activeDragIDs: [UUID] = []
    private var mouseDownEvent: NSEvent?
    private var isDragging = false
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var windowDragStartMouse: NSPoint?
    private var windowDragStartOrigin: NSPoint?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Drag all staged files")
        setAccessibilityHelp("Drag all staged files to another app, or click to open the transfer manifest")
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        needsDisplay = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: isInactive ? .arrow : .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.option) {
            if let window {
                windowDragStartMouse = NSEvent.mouseLocation
                windowDragStartOrigin = window.frame.origin
            }
            return
        }
        guard !isInactive else { return }
        snapshot = items
        mouseDownEvent = event
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        if let startMouse = windowDragStartMouse, let startOrigin = windowDragStartOrigin {
            moveWindowInDrag(self, startMouse: startMouse, startOrigin: startOrigin)
            return
        }
        guard !isInactive,
              !isDragging,
              let mouseDownEvent,
              let shelf,
              dragDistance(from: mouseDownEvent, to: event) >= 4,
              !snapshot.isEmpty,
              snapshot == items else { return }
        guard validateDragOffer(snapshot, shelf: shelf) else {
            self.mouseDownEvent = nil
            isDragging = true
            return
        }
        isDragging = true
        activeDragIDs = snapshot.map(\.id)
        shelf.beginDrag(ids: activeDragIDs)
        window?.invalidateCursorRects(for: self)
        beginDraggingSession(
            with: makeStagedDraggingItems(items: snapshot, event: event, view: self),
            event: event,
            source: self
        )
    }

    override func mouseUp(with event: NSEvent) {
        if windowDragStartMouse != nil {
            windowDragStartMouse = nil
            windowDragStartOrigin = nil
            return
        }
        if !isDragging && !isInactive {
            onExpand?()
        }
        mouseDownEvent = nil
        isDragging = false
        window?.invalidateCursorRects(for: self)
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        shelf?.endDrag(ids: activeDragIDs)
        activeDragIDs = []
        mouseDownEvent = nil
        isDragging = false
        window?.invalidateCursorRects(for: self)
    }
}
