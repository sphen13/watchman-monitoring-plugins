// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "CheckFolderSizes",
    platforms: [
        .macOS(.v10_15)
    ],
    products: [
        .executable(name: "check-folder-sizes", targets: ["CheckFolderSizes"])
    ],
    targets: [
        .target(name: "FolderSizeCore"),
        .executableTarget(
            name: "CheckFolderSizes",
            dependencies: ["FolderSizeCore"]
        ),
        .testTarget(
            name: "FolderSizeCoreTests",
            dependencies: ["FolderSizeCore"]
        )
    ]
)
