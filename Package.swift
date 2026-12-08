// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TokenManager",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "TokenManager", targets: ["TokenManager"])
    ],
    targets: [
        .executableTarget(
            name: "TokenManager",
            path: "Sources/TokenManager",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(
            name: "TokenManagerTests",
            dependencies: ["TokenManager"],
            path: "Tests/TokenManagerTests"
        )
    ]
)
