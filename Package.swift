// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LaunchDeck",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LaunchDeck", targets: ["LaunchDeck"])
    ],
    targets: [
        .target(
            name: "CMultitouch",
            path: "Sources/CMultitouch",
            publicHeadersPath: "include"
        ),
        .executableTarget(
            name: "LaunchDeck",
            dependencies: ["CMultitouch"],
            path: "Sources/LaunchDeck",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreServices")
            ]
        )
    ]
)
