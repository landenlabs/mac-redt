// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacRedt",
    platforms: [.macOS(.v13)],
    targets: [
        // Scan / match / delete logic. No UI, so it is unit-testable.
        .target(
            name: "RedtCore",
            path: "Sources/RedtCore"
        ),
        .executableTarget(
            name: "MacRedt",
            dependencies: ["RedtCore"],
            path: "Sources/MacRedt"
        ),
        .testTarget(
            name: "RedtCoreTests",
            dependencies: ["RedtCore"],
            path: "Tests/RedtCoreTests"
        ),
    ]
)
