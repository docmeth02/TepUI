// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "speed",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "TepUI", path: "../..")],
    targets: [.executableTarget(name: "speed", dependencies: [.product(name: "TepCore", package: "TepUI")])]
)
