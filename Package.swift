// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PadBeats",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "PadBeatsCore",
            targets: ["PadBeatsCore"]
        ),
        .executable(
            name: "PadBeatsApp",
            targets: ["PadBeatsApp"]
        )
    ],
    targets: [
        .target(
            name: "CMultitouchSupport",
            path: "Sources/CMultitouchSupport",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("CoreFoundation"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .target(
            name: "PadBeatsCore",
            dependencies: ["CMultitouchSupport"],
            path: "Sources/PadBeatsCore",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "PadBeatsApp",
            dependencies: ["PadBeatsCore"],
            path: "Sources/PadBeatsApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "PadBeatsTests",
            dependencies: ["PadBeatsCore", "CMultitouchSupport"],
            path: "Tests/PadBeatsTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
