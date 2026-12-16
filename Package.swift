// swift-tools-version:6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "ScreenRec",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "ScreenRec", targets: ["ScreenRec"])],
    targets: [
        .target(
            name: "CLame",
            path: "Sources/CLame",
            exclude: ["COPYING"],
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("."),
                .unsafeFlags(["-w", "-UDEBUG"]),
            ]
        ),
        .target(name: "ScreenRecCore", dependencies: ["CLame"], swiftSettings: v5),
        .executableTarget(name: "ScreenRec", dependencies: ["ScreenRecCore"], swiftSettings: v5),
        .testTarget(name: "ScreenRecCoreTests", dependencies: ["ScreenRecCore"], swiftSettings: v5),
    ]
)
