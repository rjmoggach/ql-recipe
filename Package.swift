// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RecipeKit",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RecipeKit", targets: ["RecipeKit"])],
    targets: [
        .target(name: "RecipeKit", path: "Sources/RecipeKit", exclude: ["Resources"]),
        .testTarget(name: "RecipeKitTests", dependencies: ["RecipeKit"], path: "Tests/RecipeKitTests"),
    ]
)
