// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "libltc",
    platforms: [.macOS(.v13)],
    products: [.library(name: "CLibLTC", type: .dynamic, targets: ["CLibLTC"])],
    targets: [
        .target(name: "CLibLTC", linkerSettings: [.linkedLibrary("m", .when(platforms: [.linux]))])
    ]
)
