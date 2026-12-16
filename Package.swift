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
#elseif os(Windows)
targets += [
    .target(name: "TrillHost", path: "Windows/Host", linkerSettings: [
        .linkedLibrary("user32"), .linkedLibrary("gdi32"), .linkedLibrary("winmm")
    ]),
    .executableTarget(name: "mytrill", dependencies: ["TrillCore", "TrillHost"], path: "Windows/App")
]
#endif
let package = Package(
    name: "mytrill",
    platforms: [.macOS(.v14)],
    products: [.library(name: "TrillCore", targets: ["TrillCore"])],
    targets: targets
)
