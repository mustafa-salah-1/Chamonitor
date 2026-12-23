// swift-tools-version:5.9
import PackageDescription

var targets: [Target] = [
    .target(name: "MonitorCore"),
    .testTarget(name: "MonitorCoreTests", dependencies: ["MonitorCore"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "Chamonitor", dependencies: ["MonitorCore"]))
#endif

let package = Package(
    name: "Chamonitor",
    platforms: [.macOS(.v13)],
    targets: targets
)
