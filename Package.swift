// swift-tools-version: 5.10
import Foundation
import PackageDescription

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let nativeLibrary = root.appendingPathComponent(".build/native/release").path
let package = Package(
    name: "TinyType",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "TinyType", targets: ["TinyType"])],
    targets: [
        .systemLibrary(name: "CTinyASR"),
        .target(name: "DictationKit", dependencies: ["CTinyASR"],
                linkerSettings: [.unsafeFlags(["-L", nativeLibrary])]),
        .executableTarget(name: "TinyType", dependencies: ["DictationKit"]),
        .testTarget(name: "DictationKitTests", dependencies: ["DictationKit"]),
        .testTarget(name: "TinyTypeTests", dependencies: ["TinyType", "DictationKit"]),
    ]
)
