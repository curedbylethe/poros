import PorosCore
import AppKit

final class MiniExpandButton: HoverControl {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Toggle expanded manifest")
        toolTip = "Toggle manifest"
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        let iconRect = NSRect(
            x: bounds.midX - 9,
            y: bounds.midY - 9,
            width: 18,
            height: 18
        )
        drawPorosIcon(.arrow, in: iconRect, color: theme.foreground)
        drawFocusOutline(in: bounds, color: theme.foreground)
    }
}

final class MiniMoveHandle: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        toolTip = "Move mini window"
        setAccessibilityRole(.handle)
        setAccessibilityLabel("Move mini window")
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        (window as? MiniPanel)?.beginMove(with: event)
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        (window as? MiniPanel)?.move(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        (window as? MiniPanel)?.endMove()
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            NSCursor.openHand.set()
        } else {
            window?.resetCursorRects()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        theme.drag.setFill()
        bounds.fill()
        let icon = NSRect(x: bounds.midX - 10, y: bounds.midY - 10, width: 20, height: 20)
        drawPorosIcon(.grip, in: icon, color: theme.dragText)
    }
}

final class MiniRootView: NSView {
    private let dragView = MiniDragView()
    private let moveHandle = MiniMoveHandle()
    private let expandButton = MiniExpandButton()
    let dropIntake = DropIntake()
    private(set) var items: [ClipItem] = []
    private(set) var isDropTargeted = false
    private(set) var isStagingDrop = false
    var onDropHighlightChange: ((Bool) -> Void)?
    var onExpand: (() -> Void)? {
        didSet {
            dragView.onExpand = onExpand
            expandButton.onClick = onExpand
        }
    }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addSubview(dragView)
        addSubview(moveHandle)
        addSubview(expandButton)
        dragView.frame = NSRect(x: 2, y: 2, width: 163, height: 45)
        moveHandle.frame = NSRect(x: 165, y: 2, width: 30, height: 45)
        expandButton.frame = NSRect(x: 195, y: 2, width: 38, height: 45)
        registerForDraggedTypes(DropIntake.draggedTypes)
        dropIntake.onStagingStateChange = { [weak self] active in
            self?.isStagingDrop = active
            self?.needsDisplay = true
        }
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func configure(shelf: Shelf) {
        dragView.shelf = shelf
        dropIntake.shelf = shelf
    }

    func configure(items: [ClipItem], isInactive: Bool) {
        self.items = items
        dragView.items = items
        dragView.isInactive = isInactive
        if items.isEmpty {
            dragView.setAccessibilityLabel("Empty shelf. Drop files here to stage, or click to open the transfer manifest.")
        } else {
            dragView.setAccessibilityLabel(
                "Drag all staged files, \(items.count) staged, \(PorosFormat.totalMegabytes(items)) MB, or drop files to stage"
            )
        }
        dragView.setAccessibilityEnabled(!isInactive)
        expandButton.setAccessibilityLabel("Toggle expanded manifest")
        window?.invalidateCursorRects(for: dragView)
        needsDisplay = true
        subviews.forEach { $0.needsDisplay = true }
    }

    private func setDropTargeted(_ targeted: Bool) {
        guard isDropTargeted != targeted else { return }
        isDropTargeted = targeted
        onDropHighlightChange?(targeted)
        needsDisplay = true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard DropIntake.canAccept(sender) else {
            setDropTargeted(false)
            return []
        }
        setDropTargeted(true)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard DropIntake.canAccept(sender) else {
            setDropTargeted(false)
            return []
        }
        setDropTargeted(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        setDropTargeted(false)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        DropIntake.canAccept(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        setDropTargeted(false)
        return dropIntake.performDrop(sender)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        setDropTargeted(false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
        subviews.forEach { $0.needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        (isDropTargeted ? theme.surfaceSelected : theme.background).setFill()
        bounds.fill()

        let counterRect = NSRect(x: 2, y: 2, width: 55, height: bounds.height - 4)
        let counterAccent = !items.isEmpty || isDropTargeted
        (counterAccent ? theme.accent : theme.unselected).setFill()
        counterRect.fill()
        let count = PorosFormat.count(items.count)
        let counterFont = NSFont.monospacedDigitSystemFont(ofSize: 28, weight: .bold)
        let countSize = PorosText.size(count, font: counterFont, kern: -1.4)
        PorosText.draw(
            count,
            at: CGPoint(
                x: counterRect.midX - countSize.width / 2,
                y: counterRect.midY - countSize.height / 2 - 1
            ),
            font: counterFont,
            color: counterAccent ? theme.onAccent : theme.unselectedText,
            kern: -1.4
        )

        let brandFont = NSFont.systemFont(ofSize: 12, weight: .bold)
        let brand = "POROS / "
        let brandSize = PorosText.size(brand, font: brandFont, kern: 0.24)
        let metaText: String
        let metaFont: NSFont
        let metaColor: NSColor
        if isDropTargeted {
            metaText = "DROP TO STAGE"
            metaFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .bold)
            metaColor = theme.accent
        } else if isStagingDrop {
            metaText = "STAGING..."
            metaFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .bold)
            metaColor = theme.accent
        } else if items.isEmpty {
            metaText = "DROP FILES"
            metaFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .regular)
            metaColor = theme.mutedInk
        } else {
            metaText = "\(PorosFormat.totalMegabytes(items)) MB · STAGED"
            metaFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .regular)
            metaColor = theme.mutedInk
        }
        let metaSize = PorosText.size(metaText, font: metaFont)
        let lineGap: CGFloat = 3
        let totalHeight = brandSize.height + lineGap + metaSize.height
        let top = 2 + (bounds.height - 4 - totalHeight) / 2
        let infoX: CGFloat = 2 + 55 + 8
        PorosText.draw(
            brand,
            at: CGPoint(x: infoX, y: top),
            font: brandFont,
            color: theme.foreground,
            kern: 0.24
        )
        drawObliqueMark(
            in: NSRect(x: infoX + brandSize.width + 1, y: top + 1, width: 13, height: 13),
            color: theme.foreground
        )
        PorosText.draw(
            metaText,
            at: CGPoint(x: infoX, y: top + brandSize.height + lineGap),
            font: metaFont,
            color: metaColor
        )

        (isDropTargeted ? theme.accent : theme.strong).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 2).fill()
        NSRect(x: 0, y: bounds.height - 2, width: bounds.width, height: 2).fill()
        NSRect(x: 0, y: 0, width: 2, height: bounds.height).fill()
        NSRect(x: bounds.width - 2, y: 0, width: 2, height: bounds.height).fill()
    }
}
