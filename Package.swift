// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Poros",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "PorosFD"),
        .target(name: "PorosCore", dependencies: ["PorosFD"]),
        .executableTarget(name: "PorosGUI", dependencies: ["PorosCore"], path: "Sources/QuickDrop"),
        .executableTarget(name: "poros", dependencies: ["PorosCore"]),
        .testTarget(name: "PorosCoreTests", dependencies: ["PorosCore"]),
        .testTarget(name: "PorosGUITests", dependencies: ["PorosGUI", "PorosCore"], path: "Tests/PorosGUITests")
    ]
)
