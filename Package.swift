// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Reflex",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReflexCore", targets: ["ReflexCore"]),
        .executable(name: "Reflex", targets: ["Reflex"]),
    ],
    targets: [
        .target(name: "ReflexCore"),
        .executableTarget(name: "Reflex", dependencies: ["ReflexCore"], resources: [.copy("Board")]),
        .testTarget(name: "ReflexCoreTests", dependencies: ["ReflexCore"]),
        .testTarget(name: "ReflexTests", dependencies: ["Reflex"]),
    ]
)
