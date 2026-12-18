// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "iClean",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "iClean", targets: ["iClean"])
    ],
    targets: [
        .executableTarget(
            name: "iClean",
            path: "Sources/iClean",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "iCleanTests",
            dependencies: ["iClean"],
            path: "Tests/iCleanTests"
        )
    ]
)
