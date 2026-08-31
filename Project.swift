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
                "XCodeShade/Resources/Preview Content/**"
            ],
            entitlements: .file(path: "XCodeShade/Resources/XCodeShade.entitlements")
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
            ]
        )
    ]
)
