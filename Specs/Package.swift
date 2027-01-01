// swift-tools-version: 6.1

import PackageDescription

// The specs are a package of their own, so that what they need, SwiftGherkin and Swift 6.1, never reaches a package
// that depends on SwiftIdempotency. Run them with `swift test --package-path Specs`.
let package = Package(
    name: "SwiftIdempotencySpecs",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(name: "SwiftIdempotency", path: ".."),
        .package(url: "https://github.com/Joseph-Cursio/SwiftGherkin.git", from: "0.1.0"),
        .package(url: "https://github.com/vapor/fluent-kit", from: "1.48.0"),
    ],
    targets: [
        // Depends on every product, so that they are all built: the steps compile the code in a feature against them.
        .testTarget(
            name: "IdempotencySpecs",
            dependencies: [
                .product(name: "SwiftIdempotency", package: "SwiftIdempotency"),
                .product(name: "SwiftIdempotencyTestSupport", package: "SwiftIdempotency"),
                .product(name: "SwiftIdempotencyPropertyBased", package: "SwiftIdempotency"),
                .product(name: "SwiftIdempotencyFluent", package: "SwiftIdempotency"),
                .product(name: "FluentKit", package: "fluent-kit"),
                .product(name: "Gherkin", package: "SwiftGherkin"),
                .product(name: "GherkinTesting", package: "SwiftGherkin"),
            ],
            path: "IdempotencySpecs"
        ),
    ]
)
