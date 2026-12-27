// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftClip",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SwiftClipCore", targets: ["SwiftClipCore"]),
        .executable(name: "SwiftClip", targets: ["SwiftClip"])
    ],
    targets: [
        .target(
            name: "SwiftClipCore",
            path: "Sources/SwiftClipCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "SwiftClip",
            dependencies: ["SwiftClipCore"],
            path: "Sources/SwiftClip",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("Vision")
            ]
        ),
        .testTarget(
            name: "SwiftClipTests",
            dependencies: ["SwiftClipCore"],
            path: "Tests/SwiftClipTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
