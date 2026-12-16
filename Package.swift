// swift-tools-version:5.9
import PackageDescription

// BuzzMasterCore has no windows in it, so its tests run anywhere.
var targets: [Target] = [
    .target(name: "BuzzMasterCore"),
    .testTarget(name: "BuzzMasterCoreTests", dependencies: ["BuzzMasterCore"]),
]
#if os(macOS)
targets += [
    .executableTarget(name: "BuzzMaster", dependencies: ["BuzzMasterCore"]),
    .testTarget(name: "BuzzMasterTests", dependencies: ["BuzzMaster", "BuzzMasterCore"]),
]
#endif

let package = Package(name: "BuzzMaster", platforms: [.macOS(.v13)], targets: targets)
