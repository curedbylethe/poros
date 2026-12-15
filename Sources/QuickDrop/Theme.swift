import PorosCore
import AppKit
import CoreGraphics

struct PorosTheme {
    let isDark: Bool

    init(_ appearance: NSAppearance) {
        isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    init(view: NSView) {
        self.init(view.effectiveAppearance)
    }

    var background: NSColor { isDark ? color(0x191B19) : color(0xECE9DC) }
    var surfaceSelected: NSColor { isDark ? color(0x292C27) : color(0xD9D5C8) }
    var foreground: NSColor { isDark ? color(0xD8D5C6) : color(0x191919) }
    var accent: NSColor { isDark ? color(0xD13B30) : color(0xB52324) }
    var mutedInk: NSColor { isDark ? color(0xB6A66C) : color(0x555149) }
    var strong: NSColor { isDark ? color(0x77796B) : color(0x191919) }
    var line: NSColor { isDark ? color(0x55594E) : color(0xAAA69B) }
    var inactive: NSColor { isDark ? color(0x42453B) : color(0xCCC8BB) }
    var onAccent: NSColor { isDark ? color(0xFFFFFF) : color(0xF3EEE1) }
    var selected: NSColor { isDark ? color(0xD8D5C6) : color(0x191919) }
    var selectedText: NSColor { isDark ? color(0x191B19) : color(0xECE9DC) }
    var unselected: NSColor { isDark ? color(0x42453B) : color(0xC9C5B9) }
    var unselectedText: NSColor { isDark ? color(0xD8D5C6) : color(0x191919) }
    var drag: NSColor { isDark ? color(0xD8D5C6) : color(0x191919) }
    var dragText: NSColor { isDark ? color(0x191B19) : color(0xECE9DC) }
    var clear: NSColor { isDark ? color(0xD8D5C6) : color(0xB52324) }

    private func color(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum PorosFormat {
    private static let locale = Locale(identifier: "en_US_POSIX")

    static func count(_ value: Int) -> String {
        String(format: "%02d", value)
    }

    static func megabytes(_ bytes: UInt64) -> String {
        String(format: "%.1f", locale: locale, Double(bytes) / 1_000_000)
    }

    static func totalMegabytes(_ items: [ClipItem]) -> String {
        let bytes = items.reduce(UInt64(0)) { $0 &+ $1.size }
        return megabytes(bytes)
    }

    static func fileMeta(_ item: ClipItem) -> String {
        let ext = item.url.pathExtension.uppercased()
        return "\(ext.isEmpty ? "FILE" : ext) / \(megabytes(item.size)) MB"
    }
}

enum PorosText {
    static func draw(
        _ string: String,
        at origin: CGPoint,
        font: NSFont,
        color: NSColor,
        kern: CGFloat = 0
    ) {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        if kern != 0 { attributes[.kern] = kern }
        (string as NSString).draw(at: origin, withAttributes: attributes)
    }

    static func size(_ string: String, font: NSFont, kern: CGFloat = 0) -> CGSize {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if kern != 0 { attributes[.kern] = kern }
        return (string as NSString).size(withAttributes: attributes)
    }

    static func drawRight(
        _ string: String,
        rightX: CGFloat,
        y: CGFloat,
        font: NSFont,
        color: NSColor,
        kern: CGFloat = 0
    ) {
        let width = size(string, font: font, kern: kern).width
        draw(string, at: CGPoint(x: rightX - width, y: y), font: font, color: color, kern: kern)
    }

    static func drawCenter(
        _ string: String,
        centerX: CGFloat,
        y: CGFloat,
        font: NSFont,
        color: NSColor,
        kern: CGFloat = 0
    ) {
        let width = size(string, font: font, kern: kern).width
        draw(string, at: CGPoint(x: centerX - width / 2, y: y), font: font, color: color, kern: kern)
    }

    static func drawTruncated(
        _ string: String,
        in rect: NSRect,
        font: NSFont,
        color: NSColor,
        kern: CGFloat = 0
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        if kern != 0 { attributes[.kern] = kern }
        (string as NSString).draw(in: rect, withAttributes: attributes)
    }
}

enum PorosIcon {
    case arrow, minus, x, grip
}

func drawPorosIcon(_ icon: PorosIcon, in rect: CGRect, color: NSColor, lineWidth: CGFloat? = nil) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let scale = rect.width / 24
    context.saveGState()
    context.translateBy(x: rect.minX, y: rect.minY)
    context.scaleBy(x: scale, y: scale)
    context.setStrokeColor(color.cgColor)
    context.setLineWidth((lineWidth ?? 1.6 * scale) / scale)
    context.setLineCap(.square)
    context.setLineJoin(.miter)
    let path = CGMutablePath()
    switch icon {
    case .arrow:
        path.move(to: CGPoint(x: 5, y: 19))
        path.addLine(to: CGPoint(x: 19, y: 5))
        path.move(to: CGPoint(x: 8, y: 5))
        path.addLine(to: CGPoint(x: 19, y: 5))
        path.addLine(to: CGPoint(x: 19, y: 16))
    case .minus:
        path.move(to: CGPoint(x: 5, y: 12))
        path.addLine(to: CGPoint(x: 19, y: 12))
    case .x:
        path.move(to: CGPoint(x: 6, y: 6))
        path.addLine(to: CGPoint(x: 18, y: 18))
        path.move(to: CGPoint(x: 18, y: 6))
        path.addLine(to: CGPoint(x: 6, y: 18))
    case .grip:
        path.move(to: CGPoint(x: 5, y: 9))
        path.addLine(to: CGPoint(x: 19, y: 9))
        path.move(to: CGPoint(x: 5, y: 15))
        path.addLine(to: CGPoint(x: 19, y: 15))
    }
    context.addPath(path)
    context.strokePath()
    context.restoreGState()
}

func drawObliqueMark(in rect: CGRect, color: NSColor) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let scale = min(rect.width, rect.height) / ObliqueCutGeometry.viewBoxSize
    let scaledSize = ObliqueCutGeometry.viewBoxSize * scale
    let originX = rect.midX - scaledSize / 2
    let originY = rect.midY - scaledSize / 2
    context.saveGState()
    context.setFillColor(color.cgColor)
    for path in ObliqueCutGeometry.outlinePaths {
        var transform = CGAffineTransform(translationX: originX, y: originY)
            .scaledBy(x: scale, y: scale)
        guard let transformed = path.copy(using: &transform) else { continue }
        context.addPath(transformed)
        context.fillPath(using: .evenOdd)
    }
    context.restoreGState()
}

func moveWindowInDrag(_ view: NSView, startMouse: NSPoint, startOrigin: NSPoint) {
    guard let window = view.window else { return }
    let current = NSEvent.mouseLocation
    window.setFrameOrigin(
        NSPoint(
            x: startOrigin.x + current.x - startMouse.x,
            y: startOrigin.y + current.y - startMouse.y
        )
    )
}

func validateDragOffer(_ items: [ClipItem], shelf: Shelf) -> Bool {
    guard !items.isEmpty else { return false }
    guard let missing = shelf.canOffer(items) else { return true }
    DispatchQueue.main.async {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Cannot drag this selection"
        alert.informativeText = "\(missing.name) is no longer available in the session snapshot spool. Re-add the file or remove it from the selection."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    return false
}

enum DragPreview {
    static let size = NSSize(width: 176, height: 54)

    static func make(items: [ClipItem], theme: PorosTheme) -> NSImage {
        let image = NSImage(size: size, flipped: true) { rect in
            let outer = NSRect(origin: .zero, size: rect.size)
            theme.background.setFill()
            outer.fill()
            theme.strong.setFill()
            NSRect(x: 0, y: 0, width: outer.width, height: 2).fill()
            NSRect(x: 0, y: outer.height - 2, width: outer.width, height: 2).fill()
            NSRect(x: 0, y: 0, width: 2, height: outer.height).fill()
            NSRect(x: outer.width - 2, y: 0, width: 2, height: outer.height).fill()

            let counterRect = NSRect(x: 2, y: 2, width: 46, height: outer.height - 4)
            theme.accent.setFill()
            counterRect.fill()
            let count = PorosFormat.count(items.count)
            let countFont = NSFont.monospacedDigitSystemFont(ofSize: 23, weight: .bold)
            let countSize = PorosText.size(count, font: countFont, kern: -1.15)
            PorosText.draw(
                count,
                at: CGPoint(
                    x: counterRect.midX - countSize.width / 2,
                    y: counterRect.midY - countSize.height / 2 - 1
                ),
                font: countFont,
                color: theme.onAccent,
                kern: -1.15
            )

            let iconRect = NSRect(x: 58, y: 33, width: 16, height: 12)
            drawDocumentIndicator(in: iconRect, color: theme.mutedInk)
            PorosText.draw(
                "STAGED",
                at: CGPoint(x: 80, y: 34),
                font: NSFont.monospacedSystemFont(ofSize: 8, weight: .semibold),
                color: theme.mutedInk,
                kern: 0.3
            )
            if let first = items.first {
                PorosText.drawTruncated(
                    first.name,
                    in: NSRect(x: 58, y: 12, width: outer.width - 70, height: 16),
                    font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                    color: theme.foreground
                )
            }
            return true
        }
        return image
    }

    private static func drawDocumentIndicator(in rect: NSRect, color: NSColor) {
        let path = NSBezierPath()
        let fold: CGFloat = 4
        path.move(to: NSPoint(x: rect.minX, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX - fold, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX, y: rect.minY + fold))
        path.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
        path.line(to: NSPoint(x: rect.minX, y: rect.maxY))
        path.close()
        path.lineWidth = 1.4
        path.lineJoinStyle = .miter
        color.setStroke()
        path.stroke()
        let lines = NSBezierPath()
        lines.move(to: NSPoint(x: rect.minX + 3, y: rect.minY + 5))
        lines.line(to: NSPoint(x: rect.maxX - 3, y: rect.minY + 5))
        lines.move(to: NSPoint(x: rect.minX + 3, y: rect.minY + 8))
        lines.line(to: NSPoint(x: rect.maxX - 5, y: rect.minY + 8))
        lines.lineWidth = 1.2
        color.setStroke()
        lines.stroke()
    }
}
