// swift-tools-version:5.9
import PackageDescription

var products: [Product] = []
var targets: [Target] = [
    // Real-time safe C: lock-free ring buffer and Core Audio IOProc.
    .target(name: "CRTAudio"),
    // System SQLite, to read HiWire projects.
    .systemLibrary(name: "CSQLite"),
    // Portable core: no AppKit, SwiftUI or Core Audio.
    .target(name: "GordoCore", dependencies: ["CRTAudio", "CSQLite", .product(name: "CLibLTC", package: "libltc")]),
    .testTarget(name: "GordoCoreTests",
                dependencies: ["GordoCore", "CRTAudio", .product(name: "CLibLTC", package: "libltc")],
                resources: [.copy("Fixtures")])
]

#if os(macOS)
products.append(.executable(name: "GordoLetras", targets: ["GordoLetras"]))
targets.append(.target(name: "GordoAudio", dependencies: ["CRTAudio"]))
targets.append(.executableTarget(name: "GordoLetras", dependencies: ["GordoCore", "GordoAudio", "CRTAudio"]))
#endif

let package = Package(
    name: "GordoLetras",
    platforms: [.macOS(.v13)],
    products: products,
    dependencies: [.package(name: "libltc", path: "ThirdParty/libltc")],
    targets: targets
)
