// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SideClick",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "SideClickCore",
            targets: ["SideClickCore"]
        ),
        .executable(
            name: "SideClickApp",
            targets: ["SideClickApp"]
        )
    ],
    targets: [
        .target(
            name: "SideClickCore"
        ),
        .executableTarget(
            name: "SideClickApp",
            dependencies: ["SideClickCore"],
            linkerSettings: [
                .linkedFramework("ApplicationServices"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("Carbon")
            ]
        ),
        .testTarget(
            name: "SideClickCoreTests",
            dependencies: ["SideClickCore"]
        )
    ]
)
