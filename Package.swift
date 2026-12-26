// swift-tools-version:5.9
// The package manifest for swift-messageformat. One library product,
// `MessageFormat`, no dependencies outside the Swift standard library and
// Foundation (and never Foundation's NumberFormatter, Locale data, or ICU
// through Foundation — see ROADMAP.md). Platform floors: Swift 5.10+,
// macOS 13+, iOS 16+, and Linux.

import PackageDescription

let package = Package(
    name: "MessageFormat",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "MessageFormat", targets: ["MessageFormat"]),
    ],
    targets: [
        .target(
            name: "MessageFormat",
            path: "Sources/MessageFormat"
        ),
        .testTarget(
            name: "MessageFormatTests",
            dependencies: ["MessageFormat"],
            path: "Tests/MessageFormatTests"
        ),
        .testTarget(
            name: "ConformanceTests",
            dependencies: ["MessageFormat"],
            path: "Tests/ConformanceTests",
            exclude: ["Conformance/conformance/spec/full"],
            resources: [
                .copy("Conformance"),
            ]
        ),
    ]
)