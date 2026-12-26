import ProjectDescription

let project = Project(
    name: "XCodeShade",
    targets: [
        .target(
            name: "XCodeShade",
            destinations: [.mac],
            product: .app,
            bundleId: "dev.andy.XCodeShade",
            deploymentTargets: .macOS("14.0"),
            infoPlist: .file(path: "XCodeShade/Resources/Info.plist"),
            sources: ["XCodeShade/Sources/**"],
            resources: [
                "XCodeShade/Resources/Assets.xcassets",
                "XCodeShade/Resources/Localizable.xcstrings",
                "XCodeShade/Resources/Preview Content/**"
            ],
            entitlements: .file(path: "XCodeShade/Resources/XCodeShade.entitlements"),
            dependencies: [
                .external(name: "Sparkle")
            ],
            settings: .settings(
                base: [
                    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
                    "DEVELOPMENT_TEAM": "QMNXFRSMX5",
                    "ENABLE_HARDENED_RUNTIME": "YES",
                    "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
                    "STRING_CATALOG_GENERATE_SYMBOLS": "YES",
                    "SWIFT_EMIT_LOC_STRINGS": "YES",
                    "SWIFT_VERSION": "6.0"
                ],
                configurations: [
                    // Automatic signing keeps local runs painless.
                    .debug(name: "Debug", settings: ["CODE_SIGN_STYLE": "Automatic"]),
                    // Notarization requires Developer ID plus the hardened runtime.
                    .release(name: "Release", settings: [
                        "CODE_SIGN_STYLE": "Manual",
                        "CODE_SIGN_IDENTITY": "Developer ID Application"
                    ])
                ]
            )
        ),
        .target(
            name: "XCodeShadeTests",
            destinations: [.mac],
            product: .unitTests,
            bundleId: "dev.andy.XCodeShadeTests",
            deploymentTargets: .macOS("14.0"),
            sources: ["XCodeShade/Tests/**"],
            dependencies: [
                .target(name: "XCodeShade")
            ],
            settings: .settings(base: ["SWIFT_VERSION": "6.0"])
        )
    ]
)
