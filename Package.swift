// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TOWebContentViewController",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "TOWebContentViewController",
            targets: ["TOWebContentViewController"]
        )
    ],
    targets: [
        .target(
            name: "TOWebContentViewController",
            path: "TOWebContentViewController",
            resources: [.process("Resources")],
            publicHeadersPath: "."
        ),
        .testTarget(
            name: "TOWebContentViewControllerTests",
            dependencies: ["TOWebContentViewController"],
            path: "Tests/TOWebContentViewControllerTests"
        ),
        .testTarget(
            name: "TOWebContentViewControllerSwiftTests",
            dependencies: ["TOWebContentViewController"],
            path: "Tests/TOWebContentViewControllerSwiftTests"
        )
    ]
)
