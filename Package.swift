// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MouseAutoClicker",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "MouseAutoClicker",
            path: "Sources/MouseAutoClicker"
        )
    ]
)
