import XCTest

final class DesignAssetsTests: XCTestCase {
    private func runGenerator(with svg: String) throws -> (status: Int32, stderr: String) {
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
        try svg.write(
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

        let output = String(
            data: stderr.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? ""
        return (process.terminationStatus, output)
    }

    func testGeneratorRejectsMalformedObliqueCutMaster() throws {
        let malformed = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 280 280">
          <g fill="currentColor">
            <path d="M 0 0 L 10 10 Z"/>
          </g>
        </svg>
        """
        let result = try runGenerator(with: malformed)
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("Expected 4 paths with 7 subpaths"), result.stderr)
    }

    func testGeneratorRejectsRelativeObliqueCutCommand() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let master = try String(
            contentsOf: repository.appendingPathComponent("Resources/ObliqueCut.svg"),
            encoding: .utf8
        )
        let relative = master.replacingOccurrences(of: "L83.5 35", with: "l39 0")
        let result = try runGenerator(with: relative)
        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.stderr.contains("Unsupported SVG path command: l"), result.stderr)
    }
}
