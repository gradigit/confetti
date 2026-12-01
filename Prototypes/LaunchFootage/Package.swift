// swift-tools-version:5.9
import PackageDescription

// Records launch-video footage: a scripted desktop scene on the built-in screen with the real
// ConfettiKit effects, captured from this app's own windows only (ScreenCaptureKit).
let package = Package(
    name: "LaunchFootage",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .executableTarget(
            name: "LaunchFootage",
            dependencies: [
                .product(name: "ConfettiKit", package: "confetti")
            ],
            path: "Sources/LaunchFootage"
        )
    ]
)
