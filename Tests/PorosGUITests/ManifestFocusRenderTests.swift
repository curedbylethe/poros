import AppKit
import XCTest
@testable import PorosCore
@testable import PorosGUI

final class ManifestFocusRenderTests: XCTestCase {
    private let root = "/private/tmp/poros-gui-tests-\(UUID().uuidString)"
    private let files = FileManager.default

    override func setUpWithError() throws {
        _ = NSApplication.shared
        try files.createDirectory(atPath: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try files.removeItem(atPath: root)
    }

    private func stageFile(_ name: String, shelf: Shelf) throws {
        let path = root + "/" + name
        try Data("payload".utf8).write(to: URL(fileURLWithPath: path))
        let sources = try SpoolStager.openAndValidateSources([path], cwd: root)
        let batch = try SpoolStager.stageBatch(
            sources: sources,
            layout: shelf.layout,
            policy: .defaultPolicy
        )
        defer { batch.cleanup() }
        let request = try Request(op: .add, batchId: batch.batchId, objects: batch.refs)
        _ = try shelf.commit(try Change(request, layout: shelf.layout))
    }

    private func findTableView(in view: NSView) -> NSTableView? {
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

    func testManifestStopsGrowingAtFiveRowsAndScrollsToSixth() throws {
        let shelf = Shelf(layout: try SpoolLayout(directory: root + "/run"))
        let visibleFrame = NSRect(x: 0, y: 0, width: 1200, height: 900)
        let rootView = ManifestRootView(frame: .zero)
        for count in 1...6 {
            try stageFile("\(count).txt", shelf: shelf)
            rootView.update(items: shelf.items)
            let height = rootView.desiredHeight(forVisibleFrame: visibleFrame)
            XCTAssertEqual(height, ManifestRootView.fixedOutsideList + CGFloat(min(count, 5)) * ManifestRootView.rowHeight)
        }

        rootView.setFrameSize(NSSize(
            width: ManifestRootView.width,
            height: rootView.desiredHeight(forVisibleFrame: visibleFrame)
        ))
        rootView.needsLayout = true
        rootView.layoutSubtreeIfNeeded()

        let tableView = try XCTUnwrap(findTableView(in: rootView))
        XCTAssertEqual(tableView.numberOfRows, 6)
        let sixthRow = tableView.rect(ofRow: 5)
        XCTAssertFalse(tableView.visibleRect.intersects(sixthRow))
        tableView.scrollRowToVisible(5)
        XCTAssertTrue(tableView.visibleRect.contains(sixthRow))
    }

    func testNoSelectionFocusOutlineRenders() throws {
        let layout = try SpoolLayout(directory: root + "/run")
        let shelf = Shelf(layout: layout)
        try stageFile("one.txt", shelf: shelf)

        let rootView = ManifestRootView(
            frame: NSRect(x: 0, y: 0, width: ManifestRootView.width, height: 340)
        )
        rootView.configure(shelf: shelf, onCollapse: {})
        let window = NSWindow(
            contentRect: rootView.bounds,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = rootView
        defer { window.orderOut(nil) }

        let tableView = try XCTUnwrap(findTableView(in: rootView))
        XCTAssertEqual(tableView.numberOfRows, 1)
        XCTAssertFalse(window.firstResponder === tableView)
        let unfocused = render(rootView)

        XCTAssertTrue(window.makeFirstResponder(tableView))
        XCTAssertTrue(window.firstResponder === tableView)
        XCTAssertTrue(tableView.selectedRowIndexes.isEmpty)
        let focused = render(rootView)

        XCTAssertGreaterThan(differingPixels(unfocused, focused), 0)
    }

    func testCapacityTickMappingAndFortyItemRender() throws {
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 0), 0)
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 1), 1)
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 2), 1)
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 3), 2)
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 38), 19)
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 39), 20)
        XCTAssertEqual(ManifestRootView.litCapacityTicks(for: 40), 20)

        let shelf = Shelf(layout: try SpoolLayout(directory: root + "/run"))
        for index in 1...40 {
            try stageFile("item-\(index).txt", shelf: shelf)
        }
        XCTAssertEqual(shelf.items.count, 40)

        let visibleFrame = NSRect(x: 0, y: 0, width: 1200, height: 900)
        let rootView = ManifestRootView(frame: .zero)
        rootView.update(items: shelf.items)
        rootView.setFrameSize(NSSize(
            width: ManifestRootView.width,
            height: rootView.desiredHeight(forVisibleFrame: visibleFrame)
        ))
        let rendered = render(rootView)
        XCTAssertGreaterThan(rendered.pixelsWide, 0)
    }
}
