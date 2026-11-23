// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Ngotak",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "Ngotak",
            path: "Sources/Ngotak"
        ),
        .testTarget(
            name: "NgotakTests",
            dependencies: ["Ngotak"],
            path: "Tests/NgotakTests"
        )
    ]
)
