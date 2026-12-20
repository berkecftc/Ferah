// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Ferah",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Ferah",
            path: "Sources/Ferah",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
