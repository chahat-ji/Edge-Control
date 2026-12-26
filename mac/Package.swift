// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MotionPad",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MotionPad", targets: ["MotionPad"])
    ],
    targets: [
        .executableTarget(
            name: "MotionPad",
            path: "Sources",
            swiftSettings: [
                .unsafeFlags(["-parse-as-library"])
            ],
            linkerSettings: [
                .linkedFramework("Cocoa"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("QuartzCore")
            ]
        ),
        .testTarget(
            name: "MotionPadTests",
            dependencies: ["MotionPad"],
            path: "Tests/MotionPadTests"
        )
    ]
)
