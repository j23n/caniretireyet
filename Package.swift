// swift-tools-version: 6.2
import Foundation
import PackageDescription

/// Library modules, in dependency order. Each one is exported as a product so
/// the app (project.yml) can link it, and gets a test target named
/// `<Module>Tests` that also depends on `TestSupport`.
let libraries: [(name: String, dependencies: [Target.Dependency])] = [
    ("Model", []),
    ("Tracker", ["Model"]),
    ("Storage", ["Model"]),
    ("Importer", ["Model"]),
    ("Prices", ["Model"]),
    ("Planner", ["Model", "Tracker"]),
    ("CloudSync", ["Model", "Storage"]),
    // What the widgets show: built from the library with Tracker's net
    // worth, change and breakdown, read by the widget extension.
    ("Glance", ["Model", "Tracker"]),
    // End-to-end encrypted sync between devices (docs/SYNC.md): the library's
    // files as Automerge documents that SyncKit (j23n/synckit) syncs, and what
    // SyncKit's shared screens ask of the app (`SyncKitUI`). The only library
    // module with third-party dependencies (CLAUDE.md). Tracker counts a month
    // again whose lines came from two devices.
    ("DeviceSync", [
        "Model", "Storage", "Tracker",
        .product(name: "SyncKit", package: "synckit"),
        .product(name: "SyncKitUI", package: "synckit"),
        .product(name: "Crypto", package: "swift-crypto"),
        .product(name: "Automerge", package: "automerge-swift"),
    ]),
    // What the app saves (docs/RECORDS.md), end-to-end encrypted and in sync
    // between devices, in SyncKit's store. The only module that reads and
    // edits the store's documents. Storage reads the folder of an earlier
    // version, whose numbers Tracker compares.
    ("RecordStorage", [
        "Model", "Storage", "Tracker",
        .product(name: "SyncKit", package: "synckit"),
        .product(name: "SyncKitUI", package: "synckit"),
        .product(name: "Automerge", package: "automerge-swift"),
    ]),
]

/// Automerge ships its Rust core prebuilt for Apple platforms only. On Linux,
/// tools/automerge-linux/setup.sh builds the same library into .deps/.
#if os(Linux)
let automergeLinker: [LinkerSetting] = [
    .unsafeFlags(["-L\(Context.packageDirectory)/.deps", "-luniffi_automerge"]),
]
#else
let automergeLinker: [LinkerSetting] = []
#endif

/// Test targets that ship resources, e.g. sample files.
let testResources: [String: [Resource]] = [
    "ImporterTests": [.copy("Samples")],
]

/// Test targets that need more than their module and `TestSupport`. The
/// importer's tests check the holdings, average cost and cash of imported
/// trades with Tracker's `TradeLedger`; `Importer` itself doesn't use it.
let testDependencies: [String: [Target.Dependency]] = [
    "ImporterTests": ["Tracker"],
    // Checks that a reload keeps the problems (`Library.problems()`) of the files it didn't read.
    "CloudSyncTests": ["Tracker"],
    // Syncs made-up libraries between devices, checked with Storage's loader.
    "DeviceSyncTests": ["Storage"],
]

let package = Package(
    name: "CanIRetireYetKit",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: libraries.map { .library(name: $0.name, targets: [$0.name]) } + [
        .executable(name: "retire", targets: ["retire"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
        // Pinned to a revision: its storage format counts from the first
        // version of this app that ships it. project.yml has the same one, for
        // SyncKit's screens.
        .package(url: "https://github.com/j23n/synckit.git", revision: "643ae54edb4697fbbc5e548135b9bbac8a111d4f"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.4.0"),
        .package(url: "https://github.com/automerge/automerge-swift.git", exact: "0.7.2"),
    ],
    targets: libraries.map { library in
        .target(
            name: library.name,
            dependencies: library.dependencies,
            // The simulation is optimized in debug builds too: without it, a
            // plan's answer takes minutes, in the app and in the tests.
            swiftSettings: library.name == "Planner" ? [.unsafeFlags(["-O"], .when(configuration: .debug))] : [],
            linkerSettings: ["DeviceSync", "RecordStorage"].contains(library.name) ? automergeLinker : []
        )
    } + libraries.map { library in
        .testTarget(
            name: "\(library.name)Tests",
            dependencies: [.target(name: library.name), "TestSupport"]
                + (testDependencies["\(library.name)Tests"] ?? []),
            resources: testResources["\(library.name)Tests"]
        )
    } + [
        // Test-only helpers, the made-up example library and the reference
        // ledgers (docs/PROGRESS.md, "Reference ledgers"). Not a product.
        .target(
            name: "TestSupport",
            dependencies: ["Model"],
            resources: [.copy("Resources/ExampleLibrary"), .copy("Resources/ExampleLibraryUS"),
                        .copy("Resources/ReferenceLedgers")]
        ),
        // The `retire` command-line tool: its commands live in `RetireCLI`,
        // a library so they can be tested, and the executable only starts it.
        // It uses Tracker for net worth, breakdowns and the change split.
        .target(
            name: "RetireCLI",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                "Model", "Tracker", "Storage", "Importer", "Planner", "Prices",
            ]
        ),
        .executableTarget(
            name: "retire",
            dependencies: ["RetireCLI"]
        ),
        .testTarget(
            name: "RetireCLITests",
            dependencies: ["RetireCLI", "TestSupport", "Model", "Storage", "Prices", "Planner", "Tracker"],
            // `Golden/` holds the expected output of `retire audit`, read and
            // rewritten in place by `AuditGoldenTests`, not shipped with the tests.
            exclude: ["Golden"],
            resources: [.copy("Samples")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
