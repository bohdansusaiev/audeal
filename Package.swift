// swift-tools-version: 6.2
import PackageDescription

/// A warning fails the build, here as in CI: fix it where it shows up.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

/// Optimised in debug builds too: reading pages takes a third of the tests' processor time otherwise.
let fast = strict + [.unsafeFlags(["-O"], .when(configuration: .debug))]

let package = Package(
    name: "Audeal",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "Audeal", targets: ["AudealMain"])
    ],
    targets: [
        // Everything that talks to YouTube Music. No UI, so `swift test` runs without the app.
        .target(name: "YTMKit", resources: [.copy("Resources/ejs")], swiftSettings: fast),
        // What the app and its desktop widgets share: the snapshot it writes for them, their buttons' intents.
        .target(name: "WidgetShared", swiftSettings: strict),
        // Replacing the app with a new version: what is checked first, and what the app and its updater
        // say to each other.
        .target(name: "UpdaterKit", swiftSettings: strict),
        // The whole app. A library, as an executable's code is compiled twice where tests use it: to run, and for them.
        .target(name: "Audeal", dependencies: ["YTMKit", "WidgetShared", "UpdaterKit"], swiftSettings: strict),
        // Only starts it: the product named Audeal.
        .executableTarget(name: "AudealMain", dependencies: ["Audeal"], swiftSettings: strict),
        // Outside the sandbox, as the app can't replace itself: package.sh wraps it as
        // Contents/XPCServices/AudealUpdater.xpc once there's a key that releases are signed with.
        .executableTarget(name: "AudealUpdater", dependencies: ["UpdaterKit"], swiftSettings: strict),
        // The desktop widgets: package.sh wraps the binary as Contents/PlugIns/AudealWidgets.appex. An app
        // extension starts in Foundation's NSExtensionMain, as Xcode links one (its LD_ENTRY_POINT).
        .executableTarget(
            name: "AudealWidgets",
            dependencies: ["WidgetShared"],
            swiftSettings: strict,
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]
        ),
        // What several test targets use: seeded cases for the fuzz tests, and a pretend YouTube Music.
        .target(name: "TestSupport", path: "Tests/TestSupport", swiftSettings: fast),
        .testTarget(
            name: "AudealTests",
            dependencies: ["Audeal", "YTMKit", "WidgetShared", "UpdaterKit", "TestSupport"],
            swiftSettings: strict
        ),
        // The real window on a made-up library, in a process of its own: it answers every request in it.
        .testTarget(
            name: "AudealUITests",
            dependencies: ["Audeal", "YTMKit", "TestSupport"],
            exclude: ["Outlines"],
            swiftSettings: strict
        ),
        // The packaged app, launched and asked from outside: only by scripts/e2e.sh, skipped in a plain `swift test`.
        .testTarget(name: "AudealE2ETests", dependencies: ["TestSupport"], swiftSettings: strict),
        .testTarget(
            name: "YTMKitTests",
            dependencies: ["YTMKit", "TestSupport"],
            resources: [.copy("Fixtures")],
            swiftSettings: strict
        )
    ]
)
