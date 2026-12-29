// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LookupCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "LookupCore", targets: ["LookupCore"])],
    targets: [
        .target(name: "LookupCore", resources: ["dictionary", "hanja", "blocks", "guesses"].map { .copy("Resources/\($0).tsv") },
                // Searching 48,000 words is too slow without this in debug builds
                swiftSettings: [.unsafeFlags(["-O"])]),
        .testTarget(name: "LookupCoreTests", dependencies: ["LookupCore"]),
    ]
)
