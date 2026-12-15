import XCTest
@testable import PorosCore

final class FormattingTests: XCTestCase {
    func testCountUsesMinimumTwoDigits() {
        XCTAssertEqual(PorosFormat.count(0), "00")
        XCTAssertEqual(PorosFormat.count(9), "09")
        XCTAssertEqual(PorosFormat.count(20), "20")
        XCTAssertEqual(PorosFormat.count(123), "123")
    }

    func testMegabytesUseDecimalMoveAndOneDecimal() {
        XCTAssertEqual(PorosFormat.megabytes(0), "0.0")
        XCTAssertEqual(PorosFormat.megabytes(1_000_000), "1.0")
        XCTAssertEqual(PorosFormat.megabytes(2_400_000), "2.4")
        XCTAssertEqual(PorosFormat.megabytes(20_100_000), "20.1")
    }

    func testFileMetaHandlesExtensionlessAndUppercaseExtensions() {
        let extensionless = URL(fileURLWithPath: "/tmp/README")
        let png = URL(fileURLWithPath: "/tmp/screenshot.png")
        XCTAssertEqual(PorosFormat.fileMeta(url: extensionless, size: 0), "FILE / 0.0 MB")
        XCTAssertEqual(PorosFormat.fileMeta(url: png, size: 1_500_000), "PNG / 1.5 MB")
    }
}
