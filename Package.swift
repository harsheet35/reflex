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
package.dependencies.append(.package(name: "Freefall", path: "ThirdParty/Freefall/app"))
package.products.append(.executable(name: "Reflex", targets: ["Reflex"]))
package.targets += [
    .executableTarget(name: "Reflex", dependencies: [
        "ReflexCore", .product(name: "FreefallCore", package: "Freefall"),
        .product(name: "FreefallClient", package: "Freefall"),
    ], resources: [.copy("Board")]),
    .testTarget(name: "ReflexTests", dependencies: ["Reflex"]),
]
#endif
