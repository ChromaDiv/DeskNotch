// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DeskNotch",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "DeskNotch", path: "Sources/DeskNotch", linkerSettings: [.linkedFramework("Carbon")])]
)
