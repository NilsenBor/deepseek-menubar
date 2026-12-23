// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeepSeekBalance",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DeepSeekBalance", targets: ["DeepSeekBalance"])
    ],
    targets: [
        .executableTarget(
            name: "DeepSeekBalance",
            path: "Sources/DeepSeekBalance"
        ),
        .testTarget(
            name: "DeepSeekBalanceTests",
            dependencies: ["DeepSeekBalance"],
            path: "Tests/DeepSeekBalanceTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
