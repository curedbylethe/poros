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
        theme.strong.setFill()
        NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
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

final class MiniRootView: NSView {
    private let dragView = MiniDragView()
    private let expandButton = MiniExpandButton()
    private(set) var items: [ClipItem] = []
    private(set) var isInactive = false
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
        addSubview(expandButton)
        dragView.frame = NSRect(x: 2, y: 2, width: 193, height: 45)
        expandButton.frame = NSRect(x: 195, y: 2, width: 38, height: 45)
        setAccessibilityRole(.group)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func configure(items: [ClipItem], isInactive: Bool) {
        self.items = items
        self.isInactive = isInactive
        dragView.items = items
        dragView.isInactive = isInactive
        dragView.setAccessibilityLabel(
            "Drag all staged files, \(items.count) staged, \(PorosFormat.totalMegabytes(items)) MB"
        )
        dragView.setAccessibilityEnabled(!isInactive)
        expandButton.setAccessibilityLabel("Toggle expanded manifest")
        window?.invalidateCursorRects(for: dragView)
        needsDisplay = true
        subviews.forEach { $0.needsDisplay = true }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
        subviews.forEach { $0.needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        theme.background.setFill()
        bounds.fill()

        let counterRect = NSRect(x: 2, y: 2, width: 55, height: bounds.height - 4)
        theme.accent.setFill()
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
            color: theme.onAccent,
            kern: -1.4
        )

        let brandFont = NSFont.systemFont(ofSize: 12, weight: .bold)
        let brand = "POROS / "
        let brandSize = PorosText.size(brand, font: brandFont, kern: 0.24)
        let metaFont = NSFont.monospacedSystemFont(ofSize: 9, weight: .regular)
        let meta = "\(PorosFormat.totalMegabytes(items)) MB · STAGED"
        let metaSize = PorosText.size(meta, font: metaFont)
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
            meta,
            at: CGPoint(x: infoX, y: top + brandSize.height + lineGap),
            font: metaFont,
            color: theme.mutedInk
        )

        theme.strong.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 2).fill()
        NSRect(x: 0, y: bounds.height - 2, width: bounds.width, height: 2).fill()
        NSRect(x: 0, y: 0, width: 2, height: bounds.height).fill()
        NSRect(x: bounds.width - 2, y: 0, width: 2, height: bounds.height).fill()
    }
}
