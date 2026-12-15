import XCTest

final class DesignAssetsTests: XCTestCase {
    func testGeneratorRejectsMalformedObliqueCutMaster() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let generator = repository.appendingPathComponent("Tools/generate-assets.swift")
        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent("poros-asset-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temporary) }

        let resources = temporary.appendingPathComponent("Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let malformed = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 280 280">
          <g fill="currentColor">
            <path d="M 0 0 L 10 10 Z"/>
          </g>
        </svg>
        """
        try malformed.write(
            to: resources.appendingPathComponent("ObliqueCut.svg"),
            atomically: true,
            encoding: .utf8
        )

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", generator.path]
        process.currentDirectoryURL = temporary
        let stderr = Pipe()
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()

        XCTAssertNotEqual(process.terminationStatus, 0)
        let output = String(
            data: stderr.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? ""
        XCTAssertTrue(output.contains("Expected 4 paths with 7 subpaths"), output)
    }
}
