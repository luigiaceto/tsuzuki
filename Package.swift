// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tsuzuki",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "TsuzukiCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "Tsuzuki", dependencies: ["TsuzukiCore"], linkerSettings: [.linkedFramework("AVKit")]),
        .testTarget(name: "TsuzukiCoreTests", dependencies: ["TsuzukiCore"]),
    ]
)
