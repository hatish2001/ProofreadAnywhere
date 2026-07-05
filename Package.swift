// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "ProofreadAnywhere",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "ProofreadAnywhere",
            path: "Sources/ProofreadAnywhere",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
