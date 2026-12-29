import Foundation
import ProjectDescription

let identifier = "dev.proteinunit.layerbay"
/// The type of a 3MF file. The system has no type for it.
let model3MF = "org.3mf.model"

/// A home server often has only an HTTP address, and it can have any name or number.
/// The app shows a warning before it sends a password to a public HTTP address.
let network: [String: Plist.Value] = [
    "NSAppTransportSecurity": ["NSAllowsArbitraryLoads": true],
    "NSLocalNetworkUsageDescription": "Layerbay connects to your Bambuddy server, for example 192.168.1.20.",
]

/// The app and its share extension read the same session. A build without a signature has no such group.
let sessionGroup: Plist.Value = .string("$(AppIdentifierPrefix)\(identifier).shared")

/// `scripts/build_tailnet.sh` makes the library. Without it, the app has no Tailscale inside.
let hasTailnet = FileManager.default.fileExists(
    atPath: URL(filePath: #filePath).deletingLastPathComponent().path + "/../.artifacts/Tailnet.xcframework",
)
let tailnet: [TargetDependency] = hasTailnet
    ? [.xcframework(path: "../.artifacts/Tailnet.xcframework"), .sdk(name: "resolv", type: .library)] : []

/// The icons that a person can select on an iPhone. `scripts/render_alternate_icons.py` makes the documents.
let alternateIcons = [
    "carbon", "paper", "tangerine", "multicolor", "newYearTree", "newYearSnow", "valentine", "nauryz", "halloween",
    "birthday", "easter",
].map { "AppIcon-" + $0 }.joined(separator: " ")

/// The app needs no document about its encryption, because it is not in the App Store of France.
/// The Tailscale library has standard algorithms that are not part of iOS. See docs/app-store.md before a change.
func info(_ keys: [String: Plist.Value]) -> InfoPlist {
    .extendingDefault(
        with: [
            "CFBundleDisplayName": "Layerbay",
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
            "CFBundleLocalizations": ["en", "ru", "kk"],
            "ITSAppUsesNonExemptEncryption": false,
        ].merging(network) { $1 }.merging(keys) { $1 },
    )
}

let project = Project(
    name: "Layerbay",
    options: .options(automaticSchemesOptions: .disabled, developmentRegion: "en"),
    packages: [.package(path: "..")],
    settings: .settings(
        base: [
            "MARKETING_VERSION": "0.19.0",
            "CURRENT_PROJECT_VERSION": "1",
            "SWIFT_VERSION": "6.0",
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            // Xcode adds large pictures of each icon for iOS 18. This makes them a little smaller.
            "ASSETCATALOG_COMPILER_OPTIMIZATION": "space",
        ],
        configurations: [.debug(name: .debug), .release(name: .release)],
    ),
    targets: [
        .target(
            name: "Layerbay",
            destinations: [.iPhone, .iPad, .mac],
            product: .app,
            bundleId: identifier,
            deploymentTargets: .multiplatform(iOS: "18.0", macOS: "15.0"),
            infoPlist: info([
                "UILaunchScreen": [:],
                "NSCameraUsageDescription": "Layerbay reads the QR code on the label of a spool.",
                "NFCReaderUsageDescription": "Layerbay reads the number of the tag on a spool.",
                "NSFaceIDUsageDescription": "Layerbay asks for Face ID before it uses your Bambuddy account.",
                "UIApplicationSceneManifest": ["UIApplicationSupportsMultipleScenes": false],
                "UISupportedInterfaceOrientations": [
                    "UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown",
                    "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight",
                ],
                "LSApplicationCategoryType": "public.app-category.utilities",
                "SessionKeychainGroup": sessionGroup,
                "NSSupportsLiveActivities": true,
                "UIBackgroundModes": ["fetch"],
                "BGTaskSchedulerPermittedIdentifiers": [.string(identifier + ".refresh")],
                "CFBundleURLTypes": [["CFBundleURLName": .string(identifier), "CFBundleURLSchemes": ["layerbay"]]],
                // "Open with Layerbay". The app reads the file in its place, and it does not change the file.
                "LSSupportsOpeningDocumentsInPlace": true,
                "CFBundleDocumentTypes": [[
                    "CFBundleTypeName": "3D model",
                    "CFBundleTypeRole": "Viewer",
                    "LSHandlerRank": "Alternate",
                    "LSItemContentTypes": [.string(model3MF), "public.standard-tesselated-geometry-format"],
                ]],
                "UTImportedTypeDeclarations": [[
                    "UTTypeIdentifier": .string(model3MF),
                    "UTTypeDescription": "3MF model",
                    "UTTypeConformsTo": ["public.data"],
                    "UTTypeTagSpecification": ["public.filename-extension": ["3mf"], "public.mime-type": ["model/3mf"]],
                ]],
            ]),
            sources: [
                "Layerbay/**/*.swift",
                "Shared/**/*.swift",
                "Intents/**/*.swift",
                "Tailnet/**/*.swift",
                "Notice/**/*.swift",
            ],
            resources: [
                "Layerbay/Assets.xcassets", "Layerbay/Icons/*.icon", "Layerbay/PrivacyInfo.xcprivacy",
                "Layerbay/AppShortcuts.xcstrings",
                "Intents/Localizable.xcstrings",
            ],
            entitlements: .file(path: "Layerbay/Layerbay.entitlements"),
            dependencies: [
                .package(product: "LayerbayUI"), .package(product: "BambuddyCore"), .package(product: "ReflexServer"),
                .target(name: "LayerbayWatchApp", condition: .when([.ios])),
                .target(name: "LayerbayShare"),
                .target(name: "LayerbayWidgets"),
                .target(name: "LayerbayNotice", condition: .when([.ios])),
                .package(product: "LayerbayWidget"),
            ] + tailnet,
            settings: .settings(base: [
                // A Mac has no selection of the icon.
                "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES[sdk=iphone*]": .string(alternateIcons),
                // The Tailscale library opens ports, and the Mac needs a permission for this.
                "CODE_SIGN_ENTITLEMENTS[sdk=macosx*]": "Layerbay/LayerbayMac.entitlements",
            ].merging(hasTailnet ? ["EXCLUDED_ARCHS": "x86_64"] : [:]) { $1 }),
        ),
        .target(
            name: "LayerbayAudit",
            destinations: [.iPhone, .iPad],
            product: .uiTests,
            bundleId: identifier + ".audit",
            deploymentTargets: .iOS("18.0"),
            sources: ["LayerbayAudit/**/*.swift"],
            dependencies: [.target(name: "Layerbay")],
        ),
        .target(
            name: "LayerbayShare",
            destinations: [.iPhone, .iPad, .mac],
            product: .appExtension,
            bundleId: identifier + ".share",
            deploymentTargets: .multiplatform(iOS: "18.0", macOS: "15.0"),
            infoPlist: info([
                "SessionKeychainGroup": sessionGroup,
                "NSExtension": [
                    "NSExtensionPointIdentifier": "com.apple.share-services",
                    "NSExtensionPrincipalClass": "$(PRODUCT_MODULE_NAME).ShareController",
                    "NSExtensionAttributes": [
                        "NSExtensionActivationRule": [
                            "NSExtensionActivationSupportsWebURLWithMaxCount": 1,
                            "NSExtensionActivationSupportsText": true,
                        ],
                    ],
                ],
            ]),
            sources: ["LayerbayShare/**/*.swift"],
            entitlements: .file(path: "LayerbayShare/LayerbayShare.entitlements"),
            dependencies: [.package(product: "LayerbayUI"), .package(product: "BambuddyCore")],
        ),
        .target(
            name: "LayerbayNotice",
            destinations: [.iPhone, .iPad],
            product: .appExtension,
            bundleId: identifier + ".notice",
            deploymentTargets: .iOS("18.0"),
            infoPlist: info([
                "SessionKeychainGroup": sessionGroup,
                "NSExtension": [
                    "NSExtensionPointIdentifier": "com.apple.usernotifications.service",
                    "NSExtensionPrincipalClass": "$(PRODUCT_MODULE_NAME).NoticeService",
                ],
            ]),
            sources: ["LayerbayNotice/**/*.swift", "Notice/**/*.swift"],
            entitlements: .file(path: "LayerbayNotice/LayerbayNotice.entitlements"),
            dependencies: [.package(product: "LayerbayUI"), .package(product: "BambuddyCore")],
        ),
        .target(
            name: "LayerbayWidgets",
            destinations: [.iPhone, .iPad, .mac],
            product: .appExtension,
            bundleId: identifier + ".widgets",
            deploymentTargets: .multiplatform(iOS: "18.0", macOS: "15.0"),
            infoPlist: info([
                "SessionKeychainGroup": sessionGroup,
                "NSSupportsLiveActivities": true,
                "NSExtension": ["NSExtensionPointIdentifier": "com.apple.widgetkit-extension"],
            ]),
            sources: ["LayerbayWidgets/**/*.swift", "Intents/**/*.swift"],
            resources: ["Intents/Localizable.xcstrings"],
            entitlements: .file(path: "LayerbayWidgets/LayerbayWidgets.entitlements"),
            dependencies: [
                .package(product: "LayerbayWidget"), .package(product: "LayerbayUI"), .package(product: "BambuddyCore"),
            ],
        ),
        .target(
            name: "LayerbayTVApp",
            destinations: [.appleTv],
            product: .app,
            productName: "LayerbayTVApp",
            // The same identifier as the iPhone app: the App Store then has one app for all devices.
            bundleId: identifier,
            deploymentTargets: .tvOS("18.0"),
            infoPlist: info(["UILaunchScreen": [:], "LSApplicationCategoryType": "public.app-category.utilities"]),
            sources: ["LayerbayTV/**/*.swift", "Shared/Introspection.swift"],
            resources: ["LayerbayTV/Assets.xcassets", "LayerbayTV/PrivacyInfo.xcprivacy"],
            dependencies: [
                .package(product: "LayerbayTV"), .package(product: "LayerbayUI"), .package(product: "BambuddyCore"),
                .package(product: "ReflexServer"),
            ],
            // The default of Tuist for tvOS has a different name, and the app then has no icon.
            settings: .settings(base: ["ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon"]),
        ),
        .target(
            name: "LayerbayTVRemote",
            destinations: [.appleTv],
            product: .uiTests,
            bundleId: identifier + ".remote",
            deploymentTargets: .tvOS("18.0"),
            sources: ["LayerbayTVRemote/**/*.swift"],
            dependencies: [.target(name: "LayerbayTVApp")],
        ),
        .target(
            name: "LayerbayWatchApp",
            destinations: [.appleWatch],
            product: .app,
            productName: "LayerbayWatchApp",
            bundleId: identifier + ".watch",
            deploymentTargets: .watchOS("11.0"),
            infoPlist: info([
                "WKApplication": true,
                "WKCompanionAppBundleIdentifier": .string(identifier),
                "WKRunsIndependentlyOfCompanionApp": true,
            ]),
            sources: ["LayerbayWatch/**/*.swift", "Shared/**/*.swift"],
            resources: ["LayerbayWatch/Assets.xcassets"],
            dependencies: [
                .package(product: "LayerbayWatch"), .package(product: "LayerbayUI"), .package(product: "BambuddyCore"),
                .package(product: "ReflexServer"),
            ],
        ),
    ],
    schemes: [("Layerbay", "Layerbay"), ("LayerbayTV", "LayerbayTVApp"), ("LayerbayWatch", "LayerbayWatchApp")].map {
        .scheme(
            name: $0.0, shared: true, buildAction: .buildAction(targets: ["\($0.1)"]),
            runAction: .runAction(configuration: .debug, executable: "\($0.1)"),
        )
    } + [
        .scheme(
            name: "LayerbayAudit", shared: true, buildAction: .buildAction(targets: ["Layerbay"]),
            testAction: .targets(["LayerbayAudit"], configuration: .debug),
        ),
        .scheme(
            name: "LayerbayTVRemote", shared: true, buildAction: .buildAction(targets: ["LayerbayTVApp"]),
            testAction: .targets(["LayerbayTVRemote"], configuration: .debug),
        ),
    ],
)
