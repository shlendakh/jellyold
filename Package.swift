// swift-tools-version:5.3
import PackageDescription

// Host-only tests for the Foundation subtitle logic. The iOS app is built by Xcode.
let package = Package(
    name: "JellyoldSubtitleTests",
    platforms: [.macOS(.v10_13)],
    targets: [
        .target(name: "jellyold", path: "jellyold/jellyold", sources: [
            "MediaStream.swift", "SubtitleTrack.swift", "Settings/SubtitleStyle.swift"
        ]),
        .testTarget(name: "jellyoldTests", dependencies: ["jellyold"], path: "jellyold/jellyoldTests")
    ]
)
