// swift-tools-version: 6.0
import PackageDescription

// SofaStreamKit  Twitch and channel logic without anything Mac-only: an iPhone app can use it as is.
// SofaStreamMac  Talks to this Mac: the `tv` command, its files and the running stream.
// SofaStream     The app itself: the screens.
let package = Package(
    name: "SofaStream",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "SofaStreamKit", targets: ["SofaStreamKit"])],
    targets: [
        .target(name: "SofaStreamKit"),
        .target(name: "SofaStreamMac", dependencies: ["SofaStreamKit"]),
        .executableTarget(name: "SofaStream", dependencies: ["SofaStreamKit", "SofaStreamMac"]),
        .testTarget(name: "SofaStreamTests", dependencies: ["SofaStream", "SofaStreamKit", "SofaStreamMac"]),
    ]
)
