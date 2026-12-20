// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DeskGlideKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "GlideKit", targets: ["GlideCore", "GlideCamera", "GlideLink"]),
        .executable(name: "DeskGlide", targets: ["DeskGlideMac"]),
        .executable(name: "LiveCameraCheck", targets: ["LiveCameraCheck"]),
    ],
    targets: [
        .target(name: "GlideFlow"),
        .target(name: "GlideCore", dependencies: ["GlideFlow"]),
        .target(name: "GlideCamera", dependencies: ["GlideCore", "GlideFlow"]),
        .target(name: "GlideLink", dependencies: ["GlideCore"]),
        .target(name: "GlideHost", dependencies: ["GlideCore", "GlideLink"]),
        .executableTarget(name: "DeskGlideMac", dependencies: ["GlideHost", "GlideLink", "GlideCore"], path: "Sources/DeskGlide"),
        .executableTarget(name: "LiveCameraCheck", dependencies: ["GlideCamera", "GlideCore"]),
        .testTarget(name: "GlideTests", dependencies: ["GlideCamera", "GlideLink", "GlideCore", "GlideHost"]),
    ]
)
