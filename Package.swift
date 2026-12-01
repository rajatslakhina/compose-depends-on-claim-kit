// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ComposeDependsOnClaimKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "ComposeDependsOnClaimKit", targets: ["ComposeDependsOnClaimKit"]),
        .executable(name: "ComposeDependsOnClaimDemo", targets: ["ComposeDependsOnClaimDemo"])
    ],
    targets: [
        .target(name: "ComposeDependsOnClaimKit"),
        .executableTarget(name: "ComposeDependsOnClaimDemo", dependencies: ["ComposeDependsOnClaimKit"]),
        .testTarget(name: "ComposeDependsOnClaimKitTests", dependencies: ["ComposeDependsOnClaimKit"])
    ],
    swiftLanguageModes: [.v6]
)
