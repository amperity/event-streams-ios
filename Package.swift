// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "event-streams-ios",
    platforms: [
        .iOS("26.0"),
        .macOS(.v12),
    ],
    products: [
        .library(name: "Amperity", targets: ["Amperity"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "AmperityCore"),
        .target(name: "Amperity", dependencies: ["AmperityCore"],
                resources: [.copy("PrivacyInfo.xcprivacy")]),
    ]
)
