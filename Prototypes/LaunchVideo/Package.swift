// swift-tools-version:5.9
import PackageDescription

// Renders the launch video offscreen, frame by frame, with Core Animation's CARenderer: the real
// ConfettiKit effects (via @testable, so build in debug) plus the motion graphics around them.
let package = Package(
    name: "LaunchVideo",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .executableTarget(
            name: "LaunchVideo",
            dependencies: [
                .product(name: "ConfettiKit", package: "confetti")
            ],
            path: "Sources/LaunchVideo"
        )
    ]
)
