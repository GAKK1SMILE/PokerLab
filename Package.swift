// swift-tools-version: 5.10
import PackageDescription
import Foundation

// The standalone macOS Command Line Tools ship Swift Testing outside the SDK.
let clt = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let standalone = !FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
    && FileManager.default.fileExists(atPath: clt + "/Testing.framework")
let package = Package(
    name: "PokerLab",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PokerCore", targets: ["PokerCore"]),
        .library(name: "PokerLabUI", targets: ["PokerLabUI"]),
        .executable(name: "PokerLab", targets: ["PokerLab"]),
        .executable(name: "ContentCheck", targets: ["ContentCheck"])
    ],
    targets: [
        .target(name: "PokerCore"),
        .target(name: "Content", dependencies: ["PokerCore"], path: ".", exclude: [
            "README.md", "PokerLab-Codex.md", "PokerLab-Preview.html", "verify.cjs", "Tests", "scripts", "docs", "Packaging", "dist", "PokerLab.xcodeproj",
            "Sources/PokerCore", "Sources/Training", "Sources/Storage", "Sources/PokerLabUI",
            "Sources/PokerLab", "Sources/ContentCheck"
        ], sources: ["Sources/Content/Catalog.swift"], resources: [.copy("PokerLab-Levels.json"), .copy("Sources/Content/Guides")]),
        .target(name: "Training", dependencies: ["PokerCore", "Content"]),
        .target(name: "Storage", dependencies: ["Training"]),
        .target(name: "PokerLabUI", dependencies: ["Training", "Storage", "Content", "PokerCore"]),
        .executableTarget(name: "PokerLab", dependencies: ["PokerLabUI"]),
        .executableTarget(name: "ContentCheck", dependencies: ["Training", "Content", "Storage", "PokerCore"]),
        .testTarget(name: "PokerLabTests", dependencies: ["PokerCore","Training","Content","Storage"],
                    swiftSettings: standalone ? [.unsafeFlags(["-F", clt, "-Xfrontend", "-disable-cross-import-overlays"])] : [],
                    linkerSettings: standalone ? [.unsafeFlags(["-F", clt, "-Xlinker", "-rpath", "-Xlinker", clt])] : [])
    ]
)
