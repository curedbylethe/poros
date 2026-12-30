import PorosCore
import AppKit

final class ManifestEmptyView: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("No files staged. Drop files here or use poros add to stage files.")
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        theme.background.setFill()
        bounds.fill()
        let line1 = "NO FILES STAGED"
        let line2 = "DROP FILES OR poros add <path>"
        let font1 = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        let font2 = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        let size1 = PorosText.size(line1, font: font1)
        let size2 = PorosText.size(line2, font: font2)
        let total = size1.height + 4 + size2.height
        let top = bounds.midY - total / 2
        PorosText.drawCenter(
            line1,
            centerX: bounds.midX,
            y: top,
            font: font1,
            color: theme.mutedInk
        )
        PorosText.drawCenter(
            line2,
            centerX: bounds.midX,
            y: top + size1.height + 4,
            font: font2,
            color: theme.mutedInk
        )
        theme.line.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

final class ManifestRowCell: NSTableCellView {
    private let removeButton = IconButton(icon: .x)
    private var item: ClipItem?
    var onRemove: ((ClipItem) -> Void)?
    var rowIndex = 0
    var isSelectedRow = false
    var showsKeyboardFocus = false

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        removeButton.iconSize = 14
        removeButton.hoverBackground = true
        removeButton.onClick = { [weak self] in
            guard let self, let item = self.item else { return }
            self.onRemove?(item)
        }
        addSubview(removeButton)
    }

    func configure(
        item: ClipItem,
        index: Int,
        selected: Bool,
        keyboardFocus: Bool,
        onRemove: @escaping (ClipItem) -> Void
    ) {
        self.item = item
        rowIndex = index
        isSelectedRow = selected
        showsKeyboardFocus = keyboardFocus
        self.onRemove = onRemove
        removeButton.setAccessibilityLabel("Remove \(item.name)")
        removeButton.toolTip = "Remove \(item.name) from the shelf"
        toolTip = "\(item.name) — \(PorosFormat.fileMeta(item))"
        setAccessibilityLabel("\(item.name), \(PorosFormat.fileMeta(item))")
        needsLayout = true
        needsDisplay = true
        removeButton.needsDisplay = true
    }

    override func layout() {
        super.layout()
        removeButton.frame = NSRect(
            x: bounds.width - 9 - 20,
            y: (bounds.height - 1 - 20) / 2,
            width: 20,
            height: 20
        )
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
        removeButton.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        if isSelectedRow {
            theme.surfaceSelected.setFill()
        } else {
            theme.background.setFill()
        }
        bounds.fill()

        let tileRect = NSRect(
            x: 9,
            y: (bounds.height - 1 - 24) / 2,
            width: 22,
            height: 24
        )
        if isSelectedRow {
            theme.selected.setFill()
        } else {
            theme.unselected.setFill()
        }
        tileRect.fill()
        let numFont = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        let num = PorosFormat.count(rowIndex + 1)
        let numSize = PorosText.size(num, font: numFont)
        PorosText.draw(
            num,
            at: CGPoint(
                x: tileRect.midX - numSize.width / 2,
                y: tileRect.midY - numSize.height / 2
            ),
            font: numFont,
            color: isSelectedRow ? theme.selectedText : theme.unselectedText
        )

        let infoX: CGFloat = 9 + 22 + 9
        let infoRight = bounds.width - 9 - 20 - 9
        let infoWidth = max(0, infoRight - infoX)
        if let item {
            let nameFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
            let metaFont = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
            let nameHeight = ceil(nameFont.ascender - nameFont.descender + 2)
            let metaHeight = ceil(metaFont.ascender - metaFont.descender + 2)
            let total = nameHeight + 2 + metaHeight
            let top = (bounds.height - 1 - total) / 2
            PorosText.drawTruncated(
                item.name,
                in: NSRect(x: infoX, y: top, width: infoWidth, height: nameHeight + 1),
                font: nameFont,
                color: theme.foreground
            )
            PorosText.drawTruncated(
                PorosFormat.fileMeta(item),
                in: NSRect(x: infoX, y: top + nameHeight + 2, width: infoWidth, height: metaHeight + 1),
                font: metaFont,
                color: theme.mutedInk
            )
        }

        theme.line.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()

        if showsKeyboardFocus {
            let focusRect = bounds.insetBy(dx: 3, dy: 3)
            let path = NSBezierPath(rect: focusRect)
            path.lineWidth = 2
            theme.foreground.setStroke()
            path.stroke()
        }
    }
}

final class ManifestTableView: NSTableView {
    var offered: [Int: ClipItem] = [:]
    var keyboardFocusActive = false
    var onFocusChange: (() -> Void)?
    private var isHandlingMouseDown = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func canDragRows(with rowIndexes: IndexSet, at mouseDownPoint: NSPoint) -> Bool {
        offered.removeAll()
        guard let root = dataSource as? ManifestRootView,
              root.prepareDragOffer(rowIndexes: rowIndexes) else {
            return false
        }
        return super.canDragRows(with: rowIndexes, at: mouseDownPoint)
    }

    override func mouseDown(with event: NSEvent) {
        isHandlingMouseDown = true
        keyboardFocusActive = false
        onFocusChange?()
        let point = convert(event.locationInWindow, from: nil)
        let clickedRow = row(at: point)
        let modifiers = event.modifierFlags.intersection([.command, .shift])
        if modifiers.isEmpty {
            if clickedRow < 0 {
                deselectAll(nil)
            } else if !selectedRowIndexes.contains(clickedRow) {
                selectRowIndexes(IndexSet(integer: clickedRow), byExtendingSelection: false)
            }
        }
        super.mouseDown(with: event)
        isHandlingMouseDown = false
        onFocusChange?()
    }

    override func keyDown(with event: NSEvent) {
        keyboardFocusActive = true
        onFocusChange?()
        super.keyDown(with: event)
    }

    override func becomeFirstResponder() -> Bool {
        let result = super.becomeFirstResponder()
        if !isHandlingMouseDown {
            keyboardFocusActive = true
        }
        onFocusChange?()
        return result
    }

    override func resignFirstResponder() -> Bool {
        keyboardFocusActive = false
        let result = super.resignFirstResponder()
        onFocusChange?()
        return result
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for row in 0..<numberOfRows {
            addCursorRect(rect(ofRow: row), cursor: .pointingHand)
        }
    }
}

private final class ManifestFocusOutlineView: NSView {
    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        let path = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        theme.foreground.setStroke()
        path.stroke()
    }
}

private final class ManifestDropOverlayView: NSView {
    var isDropTargeted = false
    var isStagingDrop = false
    var listRect: NSRect = .zero

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard isDropTargeted || isStagingDrop else { return }
        let theme = PorosTheme(view: self)

        if isDropTargeted {
            theme.accent.setFill()
            NSRect(x: 0, y: 0, width: bounds.width, height: 3).fill()
            NSRect(x: 0, y: bounds.height - 3, width: bounds.width, height: 3).fill()
            NSRect(x: 0, y: 0, width: 3, height: bounds.height).fill()
            NSRect(x: bounds.width - 3, y: 0, width: 3, height: bounds.height).fill()

            theme.background.withAlphaComponent(0.88).setFill()
            listRect.fill()

            let inner = listRect.insetBy(dx: 6, dy: 6)
            let framePath = NSBezierPath(rect: inner)
            framePath.lineWidth = 2
            theme.accent.setStroke()
            framePath.stroke()

            let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .bold)
            let label = "DROP TO STAGE"
            let size = PorosText.size(label, font: font, kern: 0.4)
            let pill = NSRect(
                x: listRect.midX - (size.width + 20) / 2,
                y: listRect.midY - (size.height + 12) / 2,
                width: size.width + 20,
                height: size.height + 12
            )
            theme.accent.setFill()
            pill.fill()
            PorosText.draw(
                label,
                at: CGPoint(x: pill.midX - size.width / 2, y: pill.midY - size.height / 2),
                font: font,
                color: theme.onAccent,
                kern: 0.4
            )
        } else if isStagingDrop {
            theme.accent.setFill()
            NSRect(x: listRect.minX, y: listRect.minY, width: listRect.width, height: 2).fill()

            let font = NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
            let label = "STAGING FILES..."
            let size = PorosText.size(label, font: font, kern: 0.3)
            let badge = NSRect(
                x: listRect.midX - (size.width + 16) / 2,
                y: listRect.minY + 10,
                width: size.width + 16,
                height: size.height + 8
            )
            theme.surfaceSelected.setFill()
            badge.fill()
            let border = NSBezierPath(rect: badge)
            border.lineWidth = 1
            theme.accent.setStroke()
            border.stroke()
            PorosText.draw(
                label,
                at: CGPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2),
                font: font,
                color: theme.accent,
                kern: 0.3
            )
        }
    }
}

final class ManifestRootView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    static let width: CGFloat = 320
    static let border: CGFloat = 2
    static let innerWidth: CGFloat = 316
    static let headerHeight: CGFloat = 47
    static let infoHeight: CGFloat = 45
    static let footerHeight: CGFloat = 91
    static let rowHeight: CGFloat = 49
    private static let maxVisibleRows = 5
    static let emptyHeight: CGFloat = 74
    static let fixedOutsideList = border * 2 + headerHeight + infoHeight + footerHeight
    static let capacityTickCount = 20

    static func litCapacityTicks(
        for itemCount: Int,
        maxEntries: Int = SpoolPolicy.defaultPolicy.maxShelfEntries
    ) -> Int {
        guard itemCount > 0, maxEntries > 0 else { return 0 }
        let clamped = min(itemCount, maxEntries)
        return min(capacityTickCount, (clamped * capacityTickCount + maxEntries - 1) / maxEntries)
    }

    weak var shelf: Shelf?
    let dropIntake = DropIntake()
    private let collapseButton = IconButton(icon: .minus)
    private let scrollView = NSScrollView()
    private let tableView = ManifestTableView()
    private let focusOutlineView = ManifestFocusOutlineView()
    private let dropOverlayView = ManifestDropOverlayView()
    private let emptyView = ManifestEmptyView()
    private let clearButton = ClearButton()
    private let dragButton = DragButton()
    private var activeSessions: [ObjectIdentifier: [UUID]] = [:]
    private(set) var items: [ClipItem] = []
    private(set) var isDropTargeted = false
    private(set) var isStagingDrop = false
    private var selectedIDs = Set<UUID>()
    private var windowDragStartMouse: NSPoint?
    private var windowDragStartOrigin: NSPoint?
    var onCollapse: (() -> Void)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = false
        setAccessibilityRole(.group)
        setAccessibilityLabel("Transfer manifest")

        collapseButton.onAccent = true
        collapseButton.hoverBackground = false
        collapseButton.setAccessibilityLabel("Collapse manifest")
        collapseButton.toolTip = "Collapse manifest"
        collapseButton.onClick = { [weak self] in self?.onCollapse?() }
        addSubview(collapseButton)

        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false
        scrollView.autoresizingMask = []
        scrollView.documentView = tableView
        addSubview(scrollView)

        focusOutlineView.isHidden = true
        addSubview(focusOutlineView, positioned: .above, relativeTo: scrollView)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("manifestFileColumn"))
        column.width = Self.innerWidth
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = Self.rowHeight
        tableView.style = .plain
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true
        tableView.selectionHighlightStyle = .none
        tableView.focusRingType = .none
        tableView.gridStyleMask = []
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.setDraggingSourceOperationMask(.copy, forLocal: false)
        tableView.setDraggingSourceOperationMask([], forLocal: true)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel("Staged files")
        tableView.onFocusChange = { [weak self] in self?.updateSelectionVisuals() }

        emptyView.autoresizingMask = []
        addSubview(emptyView)

        clearButton.setAccessibilityLabel("CLEAR")
        clearButton.onClick = { [weak self] in self?.clearShelf() }
        addSubview(clearButton)

        dragButton.onSelectAll = { [weak self] in self?.selectAll() }
        addSubview(dragButton)

        dropOverlayView.isHidden = true
        addSubview(dropOverlayView)
        registerForDraggedTypes(DropIntake.draggedTypes)
        dropIntake.onStagingStateChange = { [weak self] active in
            guard let self else { return }
            self.isStagingDrop = active
            self.updateDropOverlay()
        }

        collapseButton.nextKeyView = tableView
        tableView.nextKeyView = clearButton
        clearButton.nextKeyView = dragButton
        dragButton.nextKeyView = collapseButton
    }

    func configure(shelf: Shelf, onCollapse: @escaping () -> Void) {
        self.shelf = shelf
        self.onCollapse = onCollapse
        dragButton.shelf = shelf
        dropIntake.shelf = shelf
        update(items: shelf.items)
    }

    private func setDropTargeted(_ targeted: Bool) {
        guard isDropTargeted != targeted else { return }
        isDropTargeted = targeted
        updateDropOverlay()
    }

    private func updateDropOverlay() {
        dropOverlayView.isDropTargeted = isDropTargeted
        dropOverlayView.isStagingDrop = isStagingDrop
        dropOverlayView.isHidden = !(isDropTargeted || isStagingDrop)
        dropOverlayView.needsDisplay = true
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

    func update(items: [ClipItem]) {
        self.items = items
        let valid = Set(items.map(\.id))
        let retainedIDs = selectedIDs.intersection(valid)
        selectedIDs = retainedIDs
        let theme = PorosTheme(view: self)
        tableView.backgroundColor = theme.background
        tableView.offered.removeAll()
        tableView.reloadData()
        let rows = IndexSet(items.indices.filter { retainedIDs.contains(items[$0].id) })
        tableView.selectRowIndexes(rows, byExtendingSelection: false)
        selectedIDs = retainedIDs
        emptyView.isHidden = !items.isEmpty
        scrollView.isHidden = items.isEmpty
        if items.isEmpty {
            tableView.window?.makeFirstResponder(nil)
        }
        updateSelectionUI()
        layoutContent()
        needsDisplay = true
        window?.invalidateCursorRects(for: tableView)
    }

    func desiredHeight(forVisibleFrame visibleFrame: NSRect) -> CGFloat {
        let maxPanelHeight = max(220, visibleFrame.height - 48)
        let maxListHeight = max(49, maxPanelHeight - Self.fixedOutsideList)
        let listHeight: CGFloat
        if items.isEmpty {
            listHeight = min(Self.emptyHeight, maxListHeight)
        } else {
            listHeight = min(CGFloat(min(items.count, Self.maxVisibleRows)) * Self.rowHeight, maxListHeight)
        }
        return Self.fixedOutsideList + listHeight
    }

    override func layout() {
        super.layout()
        layoutContent()
    }

    private func layoutContent() {
        let height = bounds.height
        let listHeight = max(0, height - Self.fixedOutsideList)
        let headerRect = NSRect(x: Self.border, y: Self.border, width: Self.innerWidth, height: Self.headerHeight)
        let infoRect = NSRect(x: Self.border, y: headerRect.maxY, width: Self.innerWidth, height: Self.infoHeight)
        let listRect = NSRect(x: Self.border, y: infoRect.maxY, width: Self.innerWidth, height: listHeight)
        let footerRect = NSRect(x: Self.border, y: listRect.maxY, width: Self.innerWidth, height: Self.footerHeight)

        collapseButton.frame = NSRect(
            x: Self.width - Self.border - 12 - 20,
            y: headerRect.midY - 10,
            width: 20,
            height: 20
        )
        scrollView.frame = listRect
        focusOutlineView.frame = listRect
        emptyView.frame = listRect
        dropOverlayView.frame = bounds
        dropOverlayView.listRect = listRect
        let selectionY = footerRect.minY + 10
        clearButton.frame = NSRect(
            x: footerRect.maxX - 9 - 44,
            y: selectionY,
            width: 44,
            height: 20
        )
        dragButton.frame = NSRect(
            x: footerRect.minX + 9,
            y: selectionY + 20 + 9,
            width: footerRect.width - 18,
            height: 42
        )

        if let column = tableView.tableColumns.first {
            column.width = Self.innerWidth
        }
        tableView.frame = NSRect(
            x: 0,
            y: 0,
            width: Self.innerWidth,
            height: max(listHeight, CGFloat(items.count) * Self.rowHeight)
        )
        tableView.tableColumns.first?.width = Self.innerWidth
    }

    private func updateSelectionUI() {
        clearButton.isEnabled = !items.isEmpty
        clearButton.needsDisplay = true
        let selectedItems = items.filter { selectedIDs.contains($0.id) }
        dragButton.items = selectedItems
        dragButton.dragEnabled = !selectedItems.isEmpty
        dragButton.setAccessibilityValue("\(selectedItems.count) selected")
        updateSelectionVisuals()
        needsDisplay = true
    }

    private func updateSelectionVisuals() {
        let focused = (window?.firstResponder === tableView) && tableView.keyboardFocusActive
        for row in 0..<items.count {
            guard let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? ManifestRowCell else {
                continue
            }
            let item = items[row]
            cell.configure(
                item: item,
                index: row,
                selected: selectedIDs.contains(item.id),
                keyboardFocus: focused && selectedIDs.contains(item.id),
                onRemove: { [weak self] item in self?.shelf?.remove(item) }
            )
        }
        tableView.needsDisplay = true
        focusOutlineView.isHidden = !(focused && selectedIDs.isEmpty && !items.isEmpty)
        focusOutlineView.needsDisplay = true
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        let theme = PorosTheme(view: self)
        tableView.backgroundColor = theme.background
        updateSelectionVisuals()
        dropOverlayView.needsDisplay = true
        needsDisplay = true
        subviews.forEach { $0.needsDisplay = true }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let headerRect = NSRect(x: Self.border, y: Self.border, width: Self.innerWidth, height: Self.headerHeight)
        if headerRect.contains(point), let window {
            windowDragStartMouse = NSEvent.mouseLocation
            windowDragStartOrigin = window.frame.origin
        } else {
            super.mouseDown(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if let startMouse = windowDragStartMouse, let startOrigin = windowDragStartOrigin {
            moveWindowInDrag(self, startMouse: startMouse, startOrigin: startOrigin)
        } else {
            super.mouseDragged(with: event)
        }
    }

    override func mouseUp(with event: NSEvent) {
        if windowDragStartMouse != nil {
            windowDragStartMouse = nil
            windowDragStartOrigin = nil
        } else {
            super.mouseUp(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = PorosTheme(view: self)
        theme.background.setFill()
        bounds.fill()

        let headerRect = NSRect(x: Self.border, y: Self.border, width: Self.innerWidth, height: Self.headerHeight)
        theme.accent.setFill()
        headerRect.fill()
        let brandFont = NSFont.systemFont(ofSize: 23, weight: .heavy)
        let brand = "POROS"
        let brandSize = PorosText.size(brand, font: brandFont, kern: -0.92)
        PorosText.draw(
            brand,
            at: CGPoint(x: headerRect.minX + 12, y: headerRect.midY - brandSize.height / 2 - 1),
            font: brandFont,
            color: theme.onAccent,
            kern: -0.92
        )
        let collapseX = Self.width - Self.border - 12 - 20
        let markRect = NSRect(
            x: collapseX - 12 - 20,
            y: headerRect.midY - 10,
            width: 20,
            height: 20
        )
        drawObliqueMark(in: markRect, color: theme.onAccent)

        let infoRect = NSRect(x: Self.border, y: headerRect.maxY, width: Self.innerWidth, height: Self.infoHeight)
        theme.background.setFill()
        infoRect.fill()
        let mono10 = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        let boldMono10 = NSFont.monospacedSystemFont(ofSize: 10, weight: .bold)
        let innerX = infoRect.minX + 9
        let innerRight = infoRect.maxX - 9
        let capacityY = infoRect.minY + 10
        PorosText.draw(
            "TRANSFER MANIFEST",
            at: CGPoint(x: innerX, y: capacityY),
            font: boldMono10,
            color: theme.foreground,
            kern: -0.25
        )
        PorosText.drawRight(
            "\(PorosFormat.count(items.count)) / \(SpoolPolicy.defaultPolicy.maxShelfEntries)",
            rightX: innerRight,
            y: capacityY,
            font: mono10,
            color: theme.foreground,
            kern: -0.25
        )
        let ticksY = capacityY + 13 + 8
        let ticksWidth = innerRight - innerX
        let gap: CGFloat = 3
        let tickCount = Self.capacityTickCount
        let litTicks = Self.litCapacityTicks(for: items.count)
        let segmentWidth = (ticksWidth - gap * CGFloat(tickCount - 1)) / CGFloat(tickCount)
        for index in 0..<tickCount {
            let x = innerX + CGFloat(index) * (segmentWidth + gap)
            if index < litTicks {
                theme.accent.setFill()
            } else {
                theme.inactive.setFill()
            }
            NSRect(x: x, y: ticksY, width: segmentWidth, height: 5).fill()
        }
        theme.strong.setFill()
        NSRect(x: infoRect.minX, y: infoRect.maxY - 1, width: infoRect.width, height: 1).fill()

        let listBottom = infoRect.maxY + max(0, bounds.height - Self.fixedOutsideList)
        let footerRect = NSRect(x: Self.border, y: listBottom, width: Self.innerWidth, height: Self.footerHeight)
        theme.background.setFill()
        footerRect.fill()
        let selectionFont = NSFont.monospacedSystemFont(ofSize: 9.5, weight: .regular)
        let selectedItems = items.filter { selectedIDs.contains($0.id) }
        let selectionText = "\(PorosFormat.count(selectedItems.count)) SELECTED / \(PorosFormat.totalMegabytes(selectedItems)) MB"
        let selectionSize = PorosText.size(selectionText, font: selectionFont, kern: -0.19)
        PorosText.draw(
            selectionText,
            at: CGPoint(
                x: footerRect.minX + 9,
                y: footerRect.minY + 10 + (20 - selectionSize.height) / 2
            ),
            font: selectionFont,
            color: theme.foreground,
            kern: -0.19
        )

        theme.strong.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: Self.border).fill()
        NSRect(x: 0, y: bounds.height - Self.border, width: bounds.width, height: Self.border).fill()
        NSRect(x: 0, y: 0, width: Self.border, height: bounds.height).fill()
        NSRect(x: bounds.width - Self.border, y: 0, width: Self.border, height: bounds.height).fill()
    }

    private func selectAll() {
        guard !items.isEmpty else { return }
        window?.makeFirstResponder(tableView)
        tableView.selectAll(nil)
    }

    private func clearShelf() {
        guard let shelf, !items.isEmpty else { return }
        if items.count > 1 {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Clear all staged files?"
            alert.informativeText = "Remove all \(items.count) entries from the Poros shelf. Original files are not deleted."
            alert.addButton(withTitle: "Clear Shelf")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() != .alertFirstButtonReturn { return }
        }
        shelf.clear()
    }

    // MARK: - Table data source and delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard items.indices.contains(row) else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("manifestRowCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? ManifestRowCell
            ?? ManifestRowCell()
        cell.identifier = identifier
        let item = items[row]
        let focused = (window?.firstResponder === tableView)
            && ((tableView as? ManifestTableView)?.keyboardFocusActive ?? false)
        cell.configure(
            item: item,
            index: row,
            selected: selectedIDs.contains(item.id),
            keyboardFocus: focused && selectedIDs.contains(item.id),
            onRemove: { [weak self] item in self?.shelf?.remove(item) }
        )
        return cell
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard let item = (tableView as? ManifestTableView)?.offered[row] else { return nil }
        return item.url as NSURL
    }

    func prepareDragOffer(rowIndexes: IndexSet) -> Bool {
        guard let shelf,
              !rowIndexes.isEmpty,
              rowIndexes.allSatisfy({ items.indices.contains($0) }) else { return false }
        let candidates = rowIndexes.map { items[$0] }
        guard validateDragOffer(candidates, shelf: shelf) else { return false }
        var offered: [Int: ClipItem] = [:]
        for row in rowIndexes {
            offered[row] = items[row]
        }
        tableView.offered = offered
        return true
    }

    func tableView(
        _ tableView: NSTableView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forRowIndexes rowIndexes: IndexSet
    ) {
        guard let table = tableView as? ManifestTableView else { return }
        let orderedRows = rowIndexes.sorted()
        let dragItems = orderedRows.compactMap { table.offered[$0] }
        let ids = dragItems.map(\.id)
        activeSessions[ObjectIdentifier(session)] = ids
        shelf?.beginDrag(ids: ids)
        guard !dragItems.isEmpty else { return }
        let preview = DragPreview.make(items: dragItems, theme: PorosTheme(view: self))
        let previewSize = DragPreview.size
        let clear = NSImage(size: NSSize(width: 1, height: 1))
        session.enumerateDraggingItems(
            options: [],
            for: nil,
            classes: [NSURL.self],
            searchOptions: [:]
        ) { draggingItem, index, _ in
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
        }
    }

    func tableView(
        _ tableView: NSTableView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        let key = ObjectIdentifier(session)
        if let ids = activeSessions.removeValue(forKey: key) {
            shelf?.endDrag(ids: ids)
        }
        (tableView as? ManifestTableView)?.offered.removeAll()
    }

    func tableView(_ tableView: NSTableView, menuForRows rows: IndexSet) -> NSMenu? {
        let menu = NSMenu()
        let item = NSMenuItem(
            title: "Remove from list",
            action: #selector(removeMenuItems(_:)),
            keyEquivalent: ""
        )
        item.target = self
        menu.addItem(item)
        return menu
    }

    @objc private func removeMenuItems(_ sender: NSMenuItem) {
        let selectedItems = tableView.selectedRowIndexes.compactMap { row in
            items.indices.contains(row) ? items[row] : nil
        }
        selectedItems.forEach { shelf?.remove($0) }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let selected = tableView.selectedRowIndexes.compactMap { row in
            items.indices.contains(row) ? items[row].id : nil
        }
        selectedIDs = Set(selected)
        updateSelectionUI()
    }
}
