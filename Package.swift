// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Maclean",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Maclean", targets: ["Maclean"])
    ],
    targets: [
        .executableTarget(
            name: "Maclean",
            path: "Sources",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuickLookUI")
            ]
        )
    ]
)
