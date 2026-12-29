// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "IconMaker", platforms: [.macOS(.v15)], dependencies: [.package(path: "../../Packages/Workshop")],
                      targets: [.executableTarget(name: "IconMaker", dependencies: ["Workshop"], swiftSettings: [.swiftLanguageMode(.v5)])])
