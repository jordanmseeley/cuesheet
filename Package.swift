// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cuesheet",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "PrompterCore", targets: ["PrompterCore"]),
        .executable(name: "cuesheet-spike", targets: ["CuesheetSpike"]),
    ],
    targets: [
        // Pure Swift: no AppKit, no Speech. Must build and test on Linux CI.
        .target(name: "PrompterCore"),
        .testTarget(
            name: "PrompterCoreTests",
            dependencies: ["PrompterCore"],
            resources: [.copy("Fixtures")]
        ),
        // Spike tooling: live mic capture + SpeechAnalyzer, file replay, and log scoring.
        // Speech-dependent code is behind `#if canImport(Speech)` so Linux still builds.
        .executableTarget(
            name: "CuesheetSpike",
            dependencies: ["PrompterCore"],
            exclude: ["Info.plist"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                // A command-line tool has no app bundle, so embed an Info.plist for the
                // microphone and speech privacy prompts.
                .unsafeFlags(
                    ["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                     "-Xlinker", "Sources/CuesheetSpike/Info.plist"],
                    .when(platforms: [.macOS])
                ),
            ]
        ),
    ]
)
