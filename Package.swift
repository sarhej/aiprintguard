// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AIPrintGuard",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "AIPrintGuardEngine", targets: ["AIPrintGuardEngine"]),
        .executable(name: "aiprintguard-cli", targets: ["AIPrintGuardCLI"]),
        .executable(name: "AIPrintGuard", targets: ["AIPrintGuardApp"])
    ],
    targets: [
        .target(
            name: "AIPrintGuardEngine",
            resources: [
                .copy("Rules")
            ]
        ),
        .executableTarget(
            name: "AIPrintGuardCLI",
            dependencies: ["AIPrintGuardEngine"]
        ),
        .executableTarget(
            name: "AIPrintGuardApp",
            dependencies: ["AIPrintGuardEngine"]
        ),
        .testTarget(
            name: "AIPrintGuardEngineTests",
            dependencies: ["AIPrintGuardEngine"]
        )
    ]
)
