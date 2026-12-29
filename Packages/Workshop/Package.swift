// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Workshop",
    platforms: [.macOS(.v15)],
    products: [.library(name: "Workshop", targets: ["Workshop"])],
    targets: [
        .target(name: "Workshop"),
        .testTarget(name: "WorkshopTests", dependencies: ["Workshop"]),
    ]
)
