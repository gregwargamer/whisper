// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WhisperMLX",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "WhisperMLX", targets: ["WhisperMLX"]),
    ],
    targets: [
        .executableTarget(
            name: "WhisperMLX",
            path: "Sources/WhisperMLX"
        ),
    ]
)
