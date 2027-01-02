// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TelexCore",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "TelexCore", targets: ["TelexCore"]),
        .executable(name: "gen-lessons", targets: ["GenLessons"]),
        .executable(name: "gen-english", targets: ["GenEnglish"]),
        .executable(name: "gen-golden", targets: ["GenGolden"]),
        .executable(name: "gen-freeze-prefixes", targets: ["GenFreezePrefixes"]),
        .executable(name: "gen-english-frequency", targets: ["GenEnglishFrequency"]),
        .executable(name: "mixed-eval", targets: ["MixedEval"])
    ],
    targets: [
        .target(
            name: "TelexCore",
            swiftSettings: [.unsafeFlags(["-Osize"], .when(platforms: [.iOS], configuration: .release))]
        ),
        .executableTarget(
            name: "GenLessons",
            dependencies: ["TelexCore"]
        ),
        .executableTarget(
            name: "GenEnglish",
            dependencies: ["TelexCore"]
        ),
        .executableTarget(
            name: "GenGolden",
            dependencies: ["TelexCore"]
        ),
        .executableTarget(
            name: "GenFreezePrefixes",
            dependencies: ["TelexCore"]
        ),
        .executableTarget(
            name: "GenEnglishFrequency",
            dependencies: ["TelexCore"]
        ),
        .target(
            name: "MixedTyping",
            dependencies: ["TelexCore"]
        ),
        .executableTarget(
            name: "MixedEval",
            dependencies: ["MixedTyping"]
        )
    ]
)
