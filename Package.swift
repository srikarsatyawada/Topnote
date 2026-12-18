// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Topnote",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Topnote", targets: ["Topnote"])
    ],
    targets: [
        .target(
            name: "TopnoteCore",
            path: "Sources/TopnoteCore"
        ),
        .executableTarget(
            name: "Topnote",
            dependencies: ["TopnoteCore"],
            path: "Sources/Topnote"
        ),
        .testTarget(
            name: "TopnoteTests",
            dependencies: ["TopnoteCore"],
            path: "Tests/TopnoteTests"
        )
    ]
)
