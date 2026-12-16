// swift-tools-version: 5.10
import PackageDescription

var targets: [Target] = [
    .target(name: "TrillCore"),
    .testTarget(name: "TrillCoreTests", dependencies: ["TrillCore"])
]
#if os(macOS)
targets += [
    .executableTarget(name: "mytrill", dependencies: ["TrillCore"]),
    .testTarget(name: "TrillTests", dependencies: ["mytrill", "TrillCore"])
]
#endif
let package = Package(
    name: "mytrill",
    platforms: [.macOS(.v14)],
    products: [.library(name: "TrillCore", targets: ["TrillCore"])],
    targets: targets
)
