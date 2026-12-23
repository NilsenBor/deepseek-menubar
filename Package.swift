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
        .target(
            name: "DeepSeekBalanceCore",
            path: "Sources/DeepSeekBalanceCore"
        ),
        .executableTarget(
            name: "DeepSeekBalance",
            dependencies: ["DeepSeekBalanceCore"],
            path: "Sources/DeepSeekBalance"
        ),
        .testTarget(
            name: "DeepSeekBalanceTests",
            dependencies: ["DeepSeekBalanceCore"],
            path: "Tests/DeepSeekBalanceTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
