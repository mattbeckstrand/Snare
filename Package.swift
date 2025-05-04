// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "Snare",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "Snare",
            targets: ["Snare"]),
    ],
    dependencies: [
        .package(url: "https://github.com/supabase-community/supabase-swift.git", from: "0.3.0"),
    ],
    targets: [
        .target(
            name: "Snare",
            dependencies: [
                .product(name: "Supabase", package: "supabase-swift"),
            ]),
        .testTarget(
            name: "SnareTests",
            dependencies: ["Snare"]),
    ]
) 