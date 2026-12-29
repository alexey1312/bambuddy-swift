// swift-tools-version: 6.1
import PackageDescription

/// Skip takes part in the build only on request. An Apple or Linux build does not download it.
let forAndroid = Context.environment["BAMBUDDY_ANDROID"] == "1"

let skipPackages: [Package.Dependency] = forAndroid ? [
    .package(url: "https://github.com/skiptools/skip.git", exact: "1.9.27"),
    .package(url: "https://github.com/skiptools/skip-fuse-ui.git", from: "1.0.0"),
    .package(url: "https://github.com/skiptools/skip-keychain.git", exact: "0.3.4"),
    .package(url: "https://github.com/skiptools/skip-kit.git", exact: "1.1.7"),
] : []

let skipProducts: [Target.Dependency] = forAndroid ? [
    .product(name: "SkipFuseUI", package: "skip-fuse-ui"),
    .product(name: "SkipKeychain", package: "skip-keychain"),
    .product(name: "SkipKit", package: "skip-kit"),
] : []

let skipPlugins: [Target.PluginUsage] = forAndroid ? [
    .plugin(name: "skipstone", package: "skip"),
] : []

var products: [Product] = [
    .library(name: "LayerbayUI", type: forAndroid ? .dynamic : nil, targets: ["LayerbayUI"]),
]

var targets: [Target] = [
    // The core. No target in this group imports a UI framework.
    .target(name: "ReflexKit"),
    .target(name: "BambuddyAPI"),
    .target(name: "BambuddyDemo", dependencies: ["BambuddyAPI"]),
    .target(name: "BambuddyCore", dependencies: ["ReflexKit", "BambuddyAPI", "BambuddyDemo"]),
    .target(name: "LayerbayDesign"),

    // The shared interface. This is the only Skip module.
    .target(
        name: "LayerbayUI",
        dependencies: ["BambuddyCore", "LayerbayDesign"] + skipProducts,
        exclude: forAndroid ? [] : ["Skip"],
        resources: [.process("Resources")],
        plugins: skipPlugins,
    ),
]

if !forAndroid {
    products += [
        .library(name: "BambuddyCore", targets: ["BambuddyCore", "BambuddyAPI", "ReflexKit"]),
        .library(name: "ReflexServer", targets: ["ReflexServer"]),
        .library(name: "LayerbayTV", targets: ["LayerbayTV"]),
        .library(name: "LayerbayWatch", targets: ["LayerbayWatch"]),
        .library(name: "LayerbayWidget", targets: ["LayerbayWidget"]),
        // One framework for the app and its extensions. Without it, each extension has its own copy of the code.
        .library(
            name: "LayerbayKit", type: .dynamic,
            targets: [
                "LayerbayUI", "LayerbayDesign", "LayerbayWidget", "BambuddyCore", "BambuddyAPI", "ReflexKit",
                "ReflexServer",
            ],
        ),
        .executable(name: "reflex", targets: ["reflex"]),
    ]
    targets += [
        .target(name: "ReflexServer", dependencies: ["ReflexKit"]),
        .executableTarget(name: "reflex", dependencies: ["ReflexKit", "ReflexServer", "BambuddyCore"]),
        .target(name: "LayerbayTV", dependencies: ["BambuddyCore", "LayerbayDesign", "LayerbayUI"]),
        .target(name: "LayerbayWatch", dependencies: ["BambuddyCore", "LayerbayDesign", "LayerbayUI"]),
        .target(name: "LayerbayWidget", dependencies: ["BambuddyCore", "LayerbayDesign", "LayerbayUI"]),
        .testTarget(name: "ReflexKitTests", dependencies: ["ReflexKit", "ReflexServer"]),
        .testTarget(name: "BambuddyAPITests", dependencies: ["BambuddyAPI"]),
        .testTarget(name: "BambuddyCoreTests", dependencies: ["BambuddyCore", "BambuddyDemo"]),
        .testTarget(name: "LayerbayDesignTests", dependencies: ["LayerbayDesign"]),
        .testTarget(
            name: "LayerbayUITests",
            dependencies: ["LayerbayUI", "LayerbayWidget", "BambuddyCore", "BambuddyDemo"],
        ),
    ]
}

#if os(Linux)
    // SwiftUI is not available on a Linux host: build the core and the tools only.
    if !forAndroid {
        let interface: Set = [
            "LayerbayUI", "LayerbayTV", "LayerbayWatch", "LayerbayWidget", "LayerbayKit", "LayerbayUITests",
        ]
        products.removeAll { interface.contains($0.name) }
        targets.removeAll { interface.contains($0.name) }
    }
#endif

let package = Package(
    name: "bambuddy-swift",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15), .tvOS(.v18), .watchOS(.v11)],
    products: products,
    dependencies: skipPackages,
    targets: targets,
    swiftLanguageModes: [.v6],
)
