// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TrackMarkingCore",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "TrackMarkingCore", targets: ["TrackMarkingCore"])
    ],
    targets: [
        .target(name: "TrackMarkingCore"),
        .testTarget(name: "TrackMarkingCoreTests", dependencies: ["TrackMarkingCore"])
    ]
)
 
