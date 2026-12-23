// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacOS27Xmas",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MacOS27Xmas", targets: ["MacOS27Xmas"])
    ],
    targets: [
        .executableTarget(
            name: "MacOS27Xmas",
            path: "Sources/MacOS27Xmas"
        )
    ]
)
