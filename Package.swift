// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Reflex",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReflexCore", targets: ["ReflexCore"]),
    ],
    targets: [
        .target(name: "ReflexCore"),
        .testTarget(name: "ReflexCoreTests", dependencies: ["ReflexCore"]),
    ]
)

#if os(macOS)
package.products.append(.executable(name: "Reflex", targets: ["Reflex"]))
package.targets += [
    .executableTarget(name: "Reflex", dependencies: ["ReflexCore"], resources: [.copy("Board")]),
    .testTarget(name: "ReflexTests", dependencies: ["Reflex"]),
]
#endif
